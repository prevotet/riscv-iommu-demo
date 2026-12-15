module outs_req_monitor #(
    parameter MAX_OUTSTANDING = 16,
    parameter BLOCK_CYCLES = 10,
    parameter type resp_slv_t = logic,
    parameter type req_iommu_t = logic

)(
    input  logic        clk_i,
    input  logic        rst_ni,

    // Signal réutilisé du request_flow_monitor
    input  logic        req_fire,
    //  Seuil d'en-vol a l'execution. ZERO = MAX_OUTSTANDING (synthese).
    input  logic [7:0]  max_outs_i,

    // =========================================================================
    //  OCCUPATION REELLE DE L'AVAL (CTRL[14] OUTS_FIX, revision JSA).
    //
    //  A 0, comportement evalue : +1 par front de requete amont (req_fire),
    //  -1 par reponse prise par le MAITRE, et deux purges -- fin de blocage et
    //  255 cycles sans activite. Les purges compensaient un defaut : les
    //  reponses que le wrapper vide lui-meme en aval pendant un blocage
    //  (r_ready/b_ready forces) ne decomptaient jamais. Mais elles ouvrent une
    //  faille, confirmee en simulation (tb_outs_evade) : un attaquant qui ne
    //  prend pas ses reponses et se tait plus de 255 cycles entre deux rafales
    //  voit son compteur remis a zero ; 150 lectures retenues en aval pour un
    //  seuil de 16, sans un seul verdict.
    //
    //  A 1 : +1 par adresse reellement transferee en aval (AW et AR, jusqu'a 2
    //  par cycle), -1 par reponse reellement prise en aval (B, ou R avec
    //  r.last), quel que soit celui qui la prend -- maitre ou drainage du
    //  wrapper. Le compteur est l'occupation de l'aval, et n'a plus besoin
    //  d'aucune purge : pendant un blocage, le drainage le fait redescendre.
    // =========================================================================
    input  logic        fix_i,
    input  logic        dn_aw_hs_i,
    input  logic        dn_ar_hs_i,
    input  req_iommu_t  req_wrapper_iommu_i,

    // Response interface (depuis IOMMU)
    input  resp_slv_t   resp_wrapper_iommu_i,
    input  req_iommu_t  req_IP_wrapper_i,


    // Outputs
    output logic        overflow_flag,
    output logic        block_req,

    // Observabilite pure (aucun effet fonctionnel) : profondeur courante du
    // compteur d'outstanding, remontee aux CSR du wrapper. Sans elle, le seul
    // temoin de la saturation etait `overflow_flag`, un booleen -- impossible de
    // savoir si l'on frole le seuil ou si l'on en est loin, ce qui est
    // exactement la question posee par SC03.
    output logic [7:0]  outstanding_o,

    // Observabilite pure (revision JSA) : occupation reelle de l'aval,
    // calculee comme sous OUTS_FIX mais TOUJOURS, quel que soit CTRL[14].
    // C'est la mesure qui manque sur carte pour voir le contournement par
    // pauses dans le bras evalue, ou le compteur fonctionnel est purge.
    output logic [7:0]  dn_occ_o
);

    // Détection des handshakes de réponses
    logic b_handshake, r_handshake;
    logic resp_complete;

    assign b_handshake  = resp_wrapper_iommu_i.b_valid && req_IP_wrapper_i.b_ready;
    assign r_handshake  = resp_wrapper_iommu_i.r_valid && req_IP_wrapper_i.r_ready && resp_wrapper_iommu_i.r.last;
    assign resp_complete = b_handshake | r_handshake;

    //  OUTS_FIX : handshakes de l'AVAL, ready effectivement presente en aval.
    logic dn_b_hs, dn_r_hs;
    logic [1:0] fix_inc, fix_dec;
    assign dn_b_hs = resp_wrapper_iommu_i.b_valid && req_wrapper_iommu_i.b_ready;
    assign dn_r_hs = resp_wrapper_iommu_i.r_valid && req_wrapper_iommu_i.r_ready
                     && resp_wrapper_iommu_i.r.last;
    assign fix_inc = {1'b0, dn_aw_hs_i} + {1'b0, dn_ar_hs_i};
    assign fix_dec = {1'b0, dn_b_hs}    + {1'b0, dn_r_hs};

    logic [7:0] dn_occ;
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            dn_occ <= 8'h0;
        end else begin
            automatic logic [9:0] o = {2'b0, dn_occ} + {8'h0, fix_inc};
            o = (o > {8'h0, fix_dec}) ? (o - {8'h0, fix_dec}) : 10'd0;
            dn_occ <= (o > 10'd255) ? 8'hFF : o[7:0];
        end
    end
    assign dn_occ_o = dn_occ;

    // Compteur de requêtes outstanding
    //  8 bits fixes : le seuil est reglable, le compteur doit porter la plus
    //  grande valeur demandable et non celle de la synthese.
    logic [7:0] outstanding;
    logic [7:0] max_outs_eff;
    assign max_outs_eff = (max_outs_i == 8'h0) ? 8'(MAX_OUTSTANDING) : max_outs_i;

    // Mécanisme de blocage temporaire (déclaré avant le compteur : la fin de
    // blocage purge l'outstanding).
    logic [$clog2(BLOCK_CYCLES):0] block_cnt;
    logic blocking;
    logic blocking_done;

    assign blocking_done = blocking && (block_cnt == BLOCK_CYCLES-1);

    // Purge si le bus est inactif. Le scénario d'attaque outstanding inonde des
    // AR avec r_ready à 0 : ces lectures ne se complètent jamais, le compteur
    // reste saturé et le verdict OUTS colle à tout le trafic qui suit — le
    // trafic MHA légitime héritait ainsi d'un faux positif. Après 255 cycles
    // sans aucune requête ni réponse, on considère le bus au repos et on purge.
    logic [7:0] idle_cnt;
    logic       idle_purge;

    assign idle_purge = !fix_i && (idle_cnt == 8'hFF) && (outstanding != 0);

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            outstanding <= 0;
            idle_cnt    <= 0;
        end else if (fix_i) begin
            //  Occupation de l'aval, saturee a 0 et a 255, sans purge.
            automatic logic [9:0] o = {2'b0, outstanding} + {8'h0, fix_inc};
            o = (o > {8'h0, fix_dec}) ? (o - {8'h0, fix_dec}) : 10'd0;
            outstanding <= (o > 10'd255) ? 8'hFF : o[7:0];
            idle_cnt    <= 0;
        end else if (blocking_done || idle_purge) begin
            outstanding <= 0;
            idle_cnt    <= 0;
        end else begin
            if (!req_fire && !resp_complete)
                idle_cnt <= idle_cnt + 1'b1;
            else
                idle_cnt <= 0;

            case ({req_fire, resp_complete})
                2'b10:   outstanding <= outstanding + 1;                        // nouvelle requête
                2'b01:   outstanding <= (outstanding == 0) ? 0 : outstanding - 1; // réponse reçue
                default: outstanding <= outstanding;                            // 00 ou 11
            endcase
        end
    end

    // Détection de l'overflow
    assign overflow_flag = (outstanding >= max_outs_eff);

    // Extension zero implicite vers 8 bits : `outstanding` est un vecteur non
    // signe de $clog2(MAX+1)+1 bits, soit 6 pour MAX_OUTSTANDING = 16.
    assign outstanding_o = outstanding;

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            block_cnt <= 0;
            blocking  <= 1'b0;
        end else begin
            // Meme correctif que request_flow_monitor (2026-09-09) : overflow_flag
            // est un NIVEAU, et se rearmer sur `overflow_flag && !blocking`
            // faisait clignoter le blocage -- BLOCK_CYCLES hauts, un bas, en
            // boucle. En profil BENCH BLOCK_CYCLES vaut 10 : le creux d'un cycle
            // suffit a laisser filer un beat W sans son AW. On tient donc le
            // blocage tant que la saturation dure.
            if (overflow_flag) begin
                blocking  <= 1'b1;
                block_cnt <= 0;
            end else if (blocking) begin
                if (block_cnt == BLOCK_CYCLES-1) begin
                    blocking  <= 1'b0; // fin du blocage
                    block_cnt <= 0;
                end else begin
                    block_cnt <= block_cnt + 1;
                end
            end
        end
    end

    assign block_req = blocking;

endmodule
