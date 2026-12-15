`timescale 1ns/1ps
// =============================================================================
//  tb_outs_evade : le moniteur d'en-vol d'ARMOR peut-il etre contourne par un
//  attaquant qui retient ses lectures et marque des pauses > 255 cycles ?
//
//  Maitre scripte (l'attaquant) : rafales de NB lectures, VALID relache entre
//  deux adresses (une adresse = un front), r_ready tenu a 0 (HOLD=1) : il ne
//  consomme jamais ses reponses. PAUSE cycles sans activite entre deux rafales.
//
//  Aval : accepte jusqu'a DN_AROUT lectures et les garde tant que la reponse
//  n'est pas prise (r_valid && r_ready cote aval). Pendant un blocage, le
//  wrapper force r_ready a 1 vers l'aval : les reponses y sont alors videes.
//
//  Mesures : occupation reelle de l'aval (lectures acceptees - reponses
//  prises), son maximum, le compteur d'en-vol du wrapper, et les episodes de
//  verdict OUTS.
// =============================================================================
module tb_outs_evade;
    localparam int unsigned AxiAddrWidth = 64;
    localparam int unsigned AxiDataWidth = 64;
    localparam int unsigned AxiUserWidth = 1;
    localparam int unsigned IdWidthDma   = ariane_soc::IdWidth - 1;
    localparam int unsigned IdWidthSlv   = ariane_soc::IdWidthSlave;
    localparam logic [23:0] ACCEL_SID    = 24'd2;

    logic clk_i  = 1'b0;
    logic rst_ni = 1'b0;
    always #5ns clk_i = ~clk_i;

    ariane_axi_soc::req_mmu_t  req_in;
    ariane_axi_soc::resp_slv_t resp_in;
    ariane_axi_soc::req_mmu_t  req_out;
    ariane_axi_soc::resp_slv_t resp_out;
    ariane_axi_soc::req_slv_t  req_csr;
    ariane_axi_soc::resp_slv_t resp_csr;
    logic [4:0] armor_verdict;

    wrapper #(
        .IdWidth            ( IdWidthDma                    ),
        .IdWidthSlv         ( IdWidthSlv                    ),
        .AddrWidth          ( AxiAddrWidth                  ),
        .UserWidth          ( AxiUserWidth                  ),
        .DevIDWidth         ( 24                            ),
        .ProcIDWidth        ( 20                            ),
        .DataWidth          ( AxiDataWidth                  ),
        .StrbWidth          ( AxiDataWidth / 8              ),
        .aw_chan_extended_t ( ariane_axi_soc::aw_chan_mmu_t ),
        .aw_chan_slv_t      ( ariane_axi_soc::aw_chan_slv_t ),
        .aw_chan_t          ( ariane_axi_soc::aw_chan_t     ),
        .w_chan_t           ( ariane_axi_soc::w_chan_t      ),
        .b_chan_t           ( ariane_axi_soc::b_chan_t      ),
        .b_chan_slv_t       ( ariane_axi_soc::b_chan_slv_t  ),
        .ar_chan_extended_t ( ariane_axi_soc::ar_chan_mmu_t ),
        .ar_chan_slv_t      ( ariane_axi_soc::ar_chan_slv_t ),
        .ar_chan_t          ( ariane_axi_soc::ar_chan_t     ),
        .r_chan_t           ( ariane_axi_soc::r_chan_t      ),
        .r_chan_slv_t       ( ariane_axi_soc::r_chan_slv_t  ),
        .req_t              ( ariane_axi_soc::req_t         ),
        .req_slv_t          ( ariane_axi_soc::req_slv_t     ),
        .resp_t             ( ariane_axi_soc::resp_t        ),
        .resp_slv_t         ( ariane_axi_soc::resp_slv_t    ),
        .req_iommu_t        ( ariane_axi_soc::req_mmu_t     )
    ) i_sec_wrap (
        .clk_i, .rst_ni,
        .req_IP_wrapper_i     ( req_in        ),
        .resp_IP_wrapper_o    ( resp_in       ),
        .resp_wrapper_iommu_i ( resp_out      ),
        .req_wrapper_iommu_o  ( req_out       ),
        .req_CPU_Wrapper__i   ( req_csr       ),
        .resp_CPU_Wrapper_o   ( resp_csr      ),
        .armor_verdict_o      ( armor_verdict )
    );

    // ---------------------------------------------------------------- params
    int unsigned NB       = 15;   // lectures par rafale
    int unsigned PAUSE    = 300;  // cycles sans activite entre rafales
    int unsigned NBURST   = 6;    // nombre de rafales
    int unsigned DN_AROUT = 64;   // lectures que l'aval peut garder
    int unsigned HOLD     = 1;    // 1 : l'attaquant ne prend jamais ses R
    int unsigned OPTS     = 0;    // bits de CTRL en plus d'ENFORCE
    int unsigned GAP      = 0;    // cycles d'attente entre deux lectures
    int unsigned MAXOUTS  = 0;    // borne d'en-vol ecrite en 0x110 (0 = synthese, 16)

    // ------------------------------------------------------------------ aval
    int unsigned dn_occ, dn_occ_max, dn_acc, dn_done;
    assign resp_out.aw_ready = 1'b0;
    assign resp_out.w_ready  = 1'b0;
    assign resp_out.b_valid  = 1'b0;
    assign resp_out.b        = '0;
    assign resp_out.ar_ready = (dn_occ < DN_AROUT);
    assign resp_out.r_valid  = (dn_occ != 0);
    always_comb begin
        resp_out.r       = '0;
        resp_out.r.data  = 64'hCAFE_BABE_DEAD_BEEF;
        resp_out.r.resp  = axi_pkg::RESP_OKAY;
        resp_out.r.last  = 1'b1;
    end

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            dn_occ <= 0; dn_occ_max <= 0; dn_acc <= 0; dn_done <= 0;
        end else begin
            automatic int unsigned o = dn_occ;
            if (req_out.ar_valid && resp_out.ar_ready) begin o = o + 1; dn_acc <= dn_acc + 1; end
            if (resp_out.r_valid && req_out.r_ready)   begin o = o - 1; dn_done <= dn_done + 1; end
            dn_occ <= o;
            if (o > dn_occ_max) dn_occ_max <= o;
        end
    end

    // ------------------------------------------------- observation du wrapper
    int unsigned outs_ep, wr_max, slverr_r, storm_ep, msi_ep;
    logic outs_q, storm_q, msi_q;
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            outs_ep <= 0; wr_max <= 0; outs_q <= 1'b0; slverr_r <= 0;
            storm_ep <= 0; storm_q <= 1'b0; msi_ep <= 0; msi_q <= 1'b0;
        end else begin
            outs_q <= i_sec_wrap.block_req_outs;
            if (i_sec_wrap.block_req_outs && !outs_q) outs_ep <= outs_ep + 1;
            storm_q <= i_sec_wrap.block_req_flow; msi_q <= i_sec_wrap.block_msi;
            if (i_sec_wrap.block_req_flow && !storm_q) storm_ep <= storm_ep + 1;
            if (i_sec_wrap.block_msi && !msi_q) msi_ep <= msi_ep + 1;
            if (i_sec_wrap.outs_depth > wr_max) wr_max <= i_sec_wrap.outs_depth;
        end
    end

    // ----------------------------------------------------------- CSR (config)
    task automatic csr_write(input logic [63:0] addr, input logic [63:0] data);
        @(posedge clk_i);
        req_csr.aw.addr <= addr; req_csr.aw.id <= 6'h2; req_csr.aw_valid <= 1'b1;
        do @(posedge clk_i); while (!resp_csr.aw_ready);
        req_csr.aw_valid <= 1'b0;
        req_csr.w.data <= data; req_csr.w.last <= 1'b1; req_csr.w.strb <= '1; req_csr.w_valid <= 1'b1;
        do @(posedge clk_i); while (!resp_csr.w_ready);
        req_csr.w_valid <= 1'b0; req_csr.b_ready <= 1'b1;
        do @(posedge clk_i); while (!resp_csr.b_valid);
        req_csr.b_ready <= 1'b0;
    endtask

    task automatic csr_read(input logic [63:0] addr, output logic [63:0] data);
        @(posedge clk_i);
        req_csr.ar.addr <= addr; req_csr.ar.id <= 6'h2; req_csr.ar.len <= 8'd0; req_csr.ar_valid <= 1'b1;
        do @(posedge clk_i); while (!resp_csr.ar_ready);
        req_csr.ar_valid <= 1'b0; req_csr.r_ready <= 1'b1;
        do @(posedge clk_i); while (!resp_csr.r_valid);
        data = resp_csr.r.data;
        @(posedge clk_i);
        req_csr.r_ready <= 1'b0;
    endtask

    // --------------------------------------------------------------- attaque
    task automatic one_read(input int unsigned k);
        int unsigned guard;
        @(posedge clk_i);
        req_in.ar.id        <= k[IdWidthDma-1:0];
        req_in.ar.addr      <= 64'h8000_0000 + 64'(k) * 64;
        req_in.ar_valid     <= 1'b1;
        guard = 0;
        do begin @(posedge clk_i); guard++; end while (!resp_in.ar_ready && guard < 5000);
        req_in.ar_valid     <= 1'b0;      // VALID relache : une adresse = un front
        repeat (GAP) @(posedge clk_i);
    endtask

    initial begin
        void'($value$plusargs("NB=%d", NB));
        void'($value$plusargs("PAUSE=%d", PAUSE));
        void'($value$plusargs("NBURST=%d", NBURST));
        void'($value$plusargs("DN_AROUT=%d", DN_AROUT));
        void'($value$plusargs("HOLD=%d", HOLD));
        void'($value$plusargs("OPTS=%d", OPTS));
        void'($value$plusargs("GAP=%d", GAP));
        void'($value$plusargs("MAXOUTS=%d", MAXOUTS));

        req_in  = '0;
        req_in.ar.size  = 3'd3; req_in.ar.burst = axi_pkg::BURST_INCR; req_in.ar.len = 8'd0;
        req_in.ar.stream_id = ACCEL_SID;
        req_in.aw.stream_id = ACCEL_SID;
        req_in.b_ready  = 1'b1;
        req_in.r_ready  = (HOLD == 0);
        req_csr = '0;
        req_csr.aw.size = 3'd3; req_csr.ar.size = 3'd3;

        repeat (10) @(posedge clk_i);
        rst_ni = 1'b1;
        repeat (10) @(posedge clk_i);
        csr_write(64'h00, {40'h0, ACCEL_SID});          // ID_CFG
        csr_write(64'h10, 64'(OPTS) | 64'd1);            // CTRL : ENFORCE + options
        if (MAXOUTS != 0) csr_write(64'h110, 64'(MAXOUTS) << 16);  // borne d'en-vol a l'execution
        repeat (20) @(posedge clk_i);

        for (int unsigned b = 0; b < NBURST; b++) begin
            for (int unsigned i = 0; i < NB; i++) one_read(b * NB + i);
            $display("[rafale %0d] aval: occ=%0d  wrapper: depth=%0d  episodes OUTS=%0d",
                     b, dn_occ, i_sec_wrap.outs_depth, outs_ep);
            repeat (PAUSE) @(posedge clk_i);
        end
        repeat (50) @(posedge clk_i);
        begin
            logic [63:0] r40;
            csr_read(64'h40, r40);
            $display("CSR 0x40 : en-vol max (compteur)=%0d, occupation reelle max de l'aval=%0d, episodes OUTS=%0d",
                     r40[39:32], r40[47:40], r40[31:0]);
        end

        $display("RESULTAT NB=%0d GAP=%0d PAUSE=%0d NBURST=%0d OPTS=%0d MAXOUTS=%0d : aval acceptees=%0d prises=%0d occ_max=%0d occ_fin=%0d | wrapper max=%0d | episodes OUTS=%0d STORM=%0d MSI=%0d",
                 NB, GAP, PAUSE, NBURST, OPTS, MAXOUTS, dn_acc, dn_done, dn_occ_max, dn_occ, wr_max, outs_ep, storm_ep, msi_ep);
        $finish;
    end
endmodule
