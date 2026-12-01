// tb_fbperf: one VDP1 command list from a full-system VRAM dump, drawn by VDP1P into vdp1_fb_pocket (SRAM model,
// M10K) with VRAM on ddram_pocket + psram_sync + the PSRAM model, under 352x224 NTSC display timing. The list is
// drawn the way Sega Rally does it: PTMR 2, FBCR 3 (frame change) and 2 (erase only) written in turn at each
// VBlank-OUT, so each list gets two frames. Per list: where the draw spent its clk_sys cycles and whether the
// next frame start cut it. See docs/sim.md "Frame bench".
//   +VRAM=<file>   512 KB big-endian VDP1 VRAM image (tb_sys +DUMPAT)
//   +LISTS=<n>     lists to draw (default 4)
`timescale 1ps/1ps

module tb_fbperf;

localparam integer T_RAM = 8730;
localparam integer TCO = 3500, TIN = 1000;

reg clk_ram = 0, clk_sys = 0;
always #(T_RAM/2) clk_ram = ~clk_ram;
initial begin #(T_RAM/2); forever begin clk_sys = ~clk_sys; #(T_RAM); end end   // rising edges together, as from the PLL
reg rst = 1'b1, rst_n = 1'b0;

// ---------------------------------------------------------------- display timing (VDP2, 352 dots, NTSC 224 lines)
localparam integer DOT = 8, HTOT = 455, HTIM_W = 25, VTOT = 263, VACT = 225;
reg [2:0] ph = 0;  reg ce_r = 1'b1;
integer hc = 0, vc = 0;
wire dce_r = (ph == 0), dce_f = (ph == 4);
reg  htim_n = 1'b1, vtim_n = 1'b1;
always @(posedge clk_sys) begin
	ph <= ph + 3'd1; ce_r <= !ce_r;
	if (ph == 7) begin
		if (hc == HTOT - 1) begin hc <= 0; vc <= (vc == VTOT - 1) ? 0 : vc + 1; end else hc <= hc + 1;
	end
	if (dce_r) begin
		htim_n <= !(hc >= HTOT - HTIM_W);
		// VDP2P2: VTIM set at the HTIM start of line 225, cleared at that of line 0
		if (hc == HTOT - HTIM_W) begin if (vc == VACT) vtim_n <= 1'b0; else if (vc == 0) vtim_n <= 1'b1; end
	end
end

// ---------------------------------------------------------------- VDP1P
wire [15:0] vdo; wire rdy_n, irq_n;
reg  [15:0] bdi = 0; reg bcs_n = 1, bad_n = 1, bdten_n = 1, breq_n = 1;
wire [18:1] va; wire [15:0] vd, vq; wire [1:0] vwe; wire vrd; wire [8:0] vblen; wire vrdy;
wire [17:1] f0a, f1a; wire [15:0] f0d, f1d, f0q, f1q, vouto; wire [1:0] f0we, f1we; wire f0rd, f1rd, frdy, frdym, fmode3, fdraw0, fsoon;
VDP1P VDP1 (
	.CLK(clk_sys), .RST_N(rst_n), .CE_R(ce_r), .CE_F(!ce_r), .EN(1'b1), .RES_N(1'b1),
	.DI(bdi), .DO(vdo), .CS_N(bcs_n), .AD_N(bad_n), .DTEN_N(bdten_n), .REQ_N(breq_n), .RDY_N(rdy_n), .IRQ_N(irq_n),
	.DCE_R(dce_r), .DCE_F(dce_f), .HTIM_N(htim_n), .VTIM_N(vtim_n), .VOUTI(16'h0000), .VOUTO(vouto),
	.VRAM_A(va), .VRAM_D(vd), .VRAM_Q(vq), .VRAM_WE(vwe), .VRAM_RD(vrd), .VRAM_BLEN(vblen), .VRAM_RDY(vrdy),
	.FB0_A(f0a), .FB0_D(f0d), .FB0_Q(f0q), .FB0_WE(f0we), .FB0_RD(f0rd),
	.FB1_A(f1a), .FB1_D(f1d), .FB1_Q(f1q), .FB1_WE(f1we), .FB1_RD(f1rd),
	.FB_RDY(frdy), .FB_MODE3(fmode3), .FB_DRAW0(fdraw0), .FB_DISP_SOON(fsoon),
	.FAST(1'b1), .BLUR_MESH(1'b0), .DBG_EXT(8'h00)
);

// ---------------------------------------------------------------- frame buffers: vdp1_fb_pocket + sram_pocket + SRAM model
wire sr_req, sr_we, sr_ready, sr_done; wire [16:0] sr_a; wire [15:0] sr_d, sr_q; wire [1:0] sr_be;
vdp1_fb_pocket fb (
	.clk_sys(clk_sys), .clk_ram(clk_ram), .rst(rst), .FB_MODE3(fmode3), .FB_DRAW0(fdraw0), .FB_DISP_SOON(fsoon),
	.FB0_A(f0a), .FB0_D(f0d), .FB0_WE(f0we), .FB0_RD(f0rd), .FB0_Q(f0q),
	.FB1_A(f1a), .FB1_D(f1d), .FB1_WE(f1we), .FB1_RD(f1rd), .FB1_Q(f1q),
	.FB_RDY(frdy), .dbg_drop(),
	.sr_req(sr_req), .sr_we(sr_we), .sr_a(sr_a), .sr_d(sr_d), .sr_be(sr_be), .sr_ready(sr_ready), .sr_q(sr_q), .sr_done(sr_done)
);
wire [16:0] sram_a; wire [15:0] sram_dq_o, sram_dq_i; wire sram_dq_oe, sram_oe_n, sram_we_n, sram_ub_n, sram_lb_n;
sram_pocket sr (
	.clk(clk_ram),
	.sram_a(sram_a), .sram_dq_o(sram_dq_o), .sram_dq_oe(sram_dq_oe), .sram_dq_i(sram_dq_i),
	.sram_oe_n(sram_oe_n), .sram_we_n(sram_we_n), .sram_ub_n(sram_ub_n), .sram_lb_n(sram_lb_n),
	.fb_req(sr_req), .fb_we(sr_we), .fb_a(sr_a), .fb_d(sr_d), .fb_be(sr_be), .fb_ready(sr_ready), .fb_q(sr_q), .fb_done(sr_done)
);
reg [16:0] a_d; reg [15:0] o_d; reg oe_d, oen_d, wen_d, ub_d, lb_d;
always @(sram_a)     a_d   <= #(TCO) sram_a;
always @(sram_dq_o)  o_d   <= #(TCO) sram_dq_o;
always @(sram_dq_oe) oe_d  <= #(TCO) sram_dq_oe;
always @(sram_oe_n)  oen_d <= #(TCO) sram_oe_n;
always @(sram_we_n)  wen_d <= #(TCO) sram_we_n;
always @(sram_ub_n)  ub_d  <= #(TCO) sram_ub_n;
always @(sram_lb_n)  lb_d  <= #(TCO) sram_lb_n;
initial begin a_d = 0; o_d = 0; oe_d = 0; oen_d = 1; wen_d = 1; ub_d = 1; lb_d = 1; end
wire [15:0] sdq;
assign sdq = oe_d ? o_d : 16'hzzzz;
reg [15:0] sdq_in;
always @(sdq) sdq_in <= #(TIN) sdq;
assign sram_dq_i = sdq_in;
wire [31:0] s_err, s_rd, s_wr;
sram_model #(.T_AA(55000)) smem (.a(a_d), .dq(sdq), .oe_n(oen_d), .we_n(wen_d), .ub_n(ub_d), .lb_n(lb_d), .errors(s_err), .n_rd(s_rd), .n_wr(s_wr));

// ---------------------------------------------------------------- VDP1 VRAM: ddram_pocket chip B
wire [15:0] vram_dout; wire vram_busy;
assign vq = vram_dout; assign vrdy = !vram_busy;
wire p0_busy, p0_rd, p0_we, p0_rlast, p0_rvalid, p1_busy, p1_rd, p1_we, p1_ws, p1_wmore, p1_wnext, p1_rlast, p1_rvalid;
wire [22:0] p0_addr, p1_addr;  wire [9:0] p0_cnt, p1_cnt;  wire [3:0] p0_be, p1_be;  wire [31:0] p0_din, p1_din;
wire [15:0] p0_rdata, p1_rdata;
ddram_pocket ddram (
	.clk(clk_ram), .rst(rst),
	.p0_busy(p0_busy), .p0_addr(p0_addr), .p0_cnt(p0_cnt), .p0_rd(p0_rd), .p0_we(p0_we), .p0_din(p0_din), .p0_be(p0_be), .p0_rdata(p0_rdata), .p0_rvalid(p0_rvalid), .p0_rlast(p0_rlast),
	.p1_busy(p1_busy), .p1_addr(p1_addr), .p1_cnt(p1_cnt), .p1_rd(p1_rd), .p1_we(p1_we), .p1_ws(p1_ws), .p1_wmore(p1_wmore), .p1_wnext(p1_wnext), .p1_din(p1_din), .p1_be(p1_be), .p1_rdata(p1_rdata), .p1_rvalid(p1_rvalid), .p1_rlast(p1_rlast),
	.ramh_addr(18'd0), .ramh_dout(), .ramh_din(32'd0), .ramh_rd(1'b0), .ramh_wr(4'd0), .ramh_busy(),
	.cdram_addr(18'd0), .cdram_dout(), .cdram_din(16'd0), .cdram_rd(1'b0), .cdram_wr(2'd0), .cdram_busy(),
	.raml_addr(21'd0), .raml_dout(), .raml_din(16'd0), .raml_rd(1'b0), .raml_wr(2'd0), .raml_busy(),
	.vdp1vram_addr(va), .vdp1vram_dout(vram_dout), .vdp1vram_din(vd), .vdp1vram_rd(vrd), .vdp1vram_wr(vwe), .vdp1vram_blen(vblen), .vdp1vram_busy(vram_busy),
	.vdp1fb_addr(18'd0), .vdp1fb_dout(), .vdp1fb_din(16'd0), .vdp1fb_rd(1'b0), .vdp1fb_wr(2'b00), .vdp1fb_busy(),
	.cdbuf_addr(13'd0), .cdbuf_dout(), .cdbuf_rd(1'b0), .cdbuf_busy(),
	.cart_addr(25'd0), .cart_dout(), .cart_din(16'd0), .cart_rd(1'b0), .cart_wr(2'd0), .cart_busy(),
	.bios_addr(26'd0), .bios_din(16'd0), .bios_wr(2'b00), .bios_busy(),
	.bsram_addr(20'd0), .bsram_dout(), .bsram_din(16'd0), .bsram_rd(1'b0), .bsram_wr(2'd0), .bsram_busy(),
	.ld_addr(22'd0), .ld_data(32'd0), .ld_wr(1'b0), .ld_busy(), .ld_raddr(22'd0), .ld_rd(1'b0), .ld_rdata(),
	.cdbuf_waddr(13'd0), .cdbuf_wdata(16'd0), .cdbuf_wwr(1'b0), .cdbuf_wbusy(),
	.ringw_addr(17'd0), .ringw_data(32'd0), .ringw_wr(1'b0), .ringw_busy(),
	.ring_addr(18'd0), .ring_dout(), .ring_rd(1'b0), .ring_busy()
);
wire [31:0] m0_err, m0_rd, m0_wr, m0_bursts, m0_cel, m0_xrow, m1_err, m1_rd, m1_wr, m1_bursts, m1_cel, m1_xrow;
psram_bench #(.INIT_US(20), .CNT_W(5), .ALIGNED(1'b1)) ps0 (
	.clk(clk_ram), .reset(rst), .busy(p0_busy), .addr(p0_addr), .cnt(p0_cnt), .rd(p0_rd), .we(p0_we), .ws(1'b0), .wmore(1'b0), .wnext(), .din(p0_din), .be(p0_be),
	.rdata(p0_rdata), .rvalid(p0_rvalid), .rlast(p0_rlast), .idle(),
	.m_err(m0_err), .m_rd(m0_rd), .m_wr(m0_wr), .m_bursts(m0_bursts), .m_cel(m0_cel), .m_xrow(m0_xrow));
psram_bench #(.INIT_US(20)) ps1 (
	.clk(clk_ram), .reset(rst), .busy(p1_busy), .addr(p1_addr), .cnt(p1_cnt), .rd(p1_rd), .we(p1_we), .ws(p1_ws), .wmore(p1_wmore), .wnext(p1_wnext), .din(p1_din), .be(p1_be),
	.rdata(p1_rdata), .rvalid(p1_rvalid), .rlast(p1_rlast), .idle(),
	.m_err(m1_err), .m_rd(m1_rd), .m_wr(m1_wr), .m_bursts(m1_bursts), .m_cel(m1_cel), .m_xrow(m1_xrow));

// ---------------------------------------------------------------- B-bus master (VDP1 register writes, one per op)
reg  [15:0] q_d [0:15]; reg [5:0] q_off [0:15]; integer q_n = 0, q_h = 0;
task automatic reg_write(input [5:0] off, input [15:0] d); begin q_off[q_n % 16] = off; q_d[q_n % 16] = d; q_n = q_n + 1; end endtask
localparam [19:0] REGW = 20'h80000;              // byte 0x100000 >> 1
integer mst = 0; reg [15:0] cur_d; reg [19:0] cur_w;
always @(posedge clk_sys) begin
	if (ce_r) begin
		breq_n <= 1'b1;
		case (mst)
		0: if (q_h != q_n) begin
			cur_w = REGW | {14'd0, q_off[q_h % 16]} >> 1; cur_d = q_d[q_h % 16]; q_h = q_h + 1;
			bcs_n <= 1'b0; bad_n <= 1'b1; bdten_n <= 1'b1;
			bdi <= {1'b0, 1'b0, 1'b0, 1'b0, cur_w[19:8]};
			mst = 1;
		end
		1: if (!rdy_n) begin bdi <= {1'b1, 1'b0, 2'b00, 4'b0000, cur_w[7:0]}; bdten_n <= 1'b1; bad_n <= 1'b1; mst = 2; end
		2: begin bad_n <= 1'b0; if (!rdy_n) begin bdi <= cur_d; bdten_n <= 1'b0; breq_n <= 1'b0; mst = 3; end end
		3: begin bdten_n <= 1'b1; bcs_n <= 1'b1; mst = 4; end
		4: mst = 5;
		5: begin bdten_n <= 1'b1; bcs_n <= 1'b1; bad_n <= 1'b1; mst = 0; end
		endcase
	end else breq_n <= 1'b1;
end

// ---------------------------------------------------------------- measurement (as tb_sys +V1PERF)
integer lists = 4, nl = 0;
integer hs [0:31]; integer hk;
integer pf_busy, pf_fbw, pf_rmw, pf_nrmw, pf_vram, pf_pat, pf_cpu, pf_t, pf_end, pf_cmd, pf_dw, pf_dwm, pf_stall, pf_held, pf_sr;
reg pf_run = 1'b0, cmd_q = 1'b0, sel_q;
task automatic pf_clear; begin
	pf_busy = 0; pf_fbw = 0; pf_rmw = 0; pf_nrmw = 0; pf_vram = 0; pf_pat = 0; pf_cpu = 0; pf_t = 0; pf_end = -1;
	pf_cmd = 0; pf_dw = 0; pf_dwm = 0; pf_stall = 0; pf_held = 0; pf_sr = 0;
	for (hk = 0; hk < 32; hk++) hs[hk] = 0;
end endtask
initial pf_clear();
// image check: a hash of the display output (VOUTO at each dot) over the list, and of the SRAM's FB0 words at its end
reg [31:0] vh = 32'd0;
always @(posedge clk_sys) if (dce_r) vh <= vh * 32'd31 + {16'd0, vouto};
function automatic [31:0] memh(); reg [31:0] h; h = 0; for (int i = 40960; i < 131072; i++) h = h * 31 + {16'd0, smem.mem[i]}; return h; endfunction
task automatic pf_print(input cut); begin
	$display("list %0d hash: display %08x sram-fb0 %08x, SRAM model errors %0d", nl, vh, memh(), s_err);
	$display("list %0d draw FB%0d: %s end %0d us | cmds %0d px %0d (M10K %0d) | busy %0d fbwait %0d rmw %0d (n %0d) vram %0d pat %0d | stall %0d held %0d sram-busy %0d (clk_ram)",
		nl, sel_q ? 0 : 1, cut ? "CUT" : "done", cut ? pf_t / 57 : pf_end / 57, pf_cmd, pf_dw, pf_dwm,
		pf_busy, pf_fbw, pf_rmw, pf_nrmw, pf_vram, pf_pat, pf_stall, pf_held, pf_sr);
	$display("   clk_ram: sr busy %0d | es0 ready: pf_go %0d write %0d fill %0d held %0d dispread %0d other-read %0d empty %0d | es3 %0d es7 %0d es5/6 %0d es2/1 %0d es4 %0d",
		hs[0], hs[1], hs[2], hs[3], hs[4], hs[5], hs[6], hs[7], hs[8], hs[9], hs[10], hs[11], hs[12]);
end endtask
always @(posedge clk_sys) if (rst_n) begin
	if (VDP1.FRAME_START) begin
		if (pf_run || pf_end >= 0) begin pf_print(pf_run); nl = nl + 1; if (nl >= lists) $finish; end
		pf_clear(); pf_run = 1'b1; sel_q = VDP1.FB_SEL; vh <= 32'd0;
	end else if (pf_run) pf_t = pf_t + 1;
	if (VDP1.DRAW_END && pf_run) begin pf_end = pf_t; pf_run = 1'b0; end
	cmd_q <= (VDP1.CMD_ST == 1);
	if (pf_run) begin
		if (VDP1.CMD_ST == 1 && !cmd_q) pf_cmd = pf_cmd + 1;
		if (|VDP1.FB_WE) begin pf_dw = pf_dw + 1; if (VDP1.FB_SEL ? 0 : VDP1.FB_A[9:1] < 192) pf_dwm = pf_dwm + 1; end
		if (VDP1.CMD_ST != 0) begin
			pf_busy = pf_busy + 1;
			if (VDP1.FBD_ST != 0 && !VDP1.FB_RDY) pf_fbw = pf_fbw + 1;
			if (VDP1.FBD_ST >= 2 && VDP1.FBD_ST <= 4) pf_rmw = pf_rmw + 1;
			if (VDP1.FBD_ST == 4 && VDP1.FB_RDY) pf_nrmw = pf_nrmw + 1;
			if (VDP1.VRAM_ST != 0 && !VDP1.VRAM_RDY) pf_vram = pf_vram + 1;
			if (VDP1.PAT_PREREAD_WAIT) pf_pat = pf_pat + 1;
		end
	end
end
always @(posedge clk_ram) if (pf_run) begin
	if (fb.stall) pf_stall = pf_stall + 1;
	if (fb.es == 0 && fb.ne && fb.sr_ready && !fb.aok) pf_held = pf_held + 1;
	if (!fb.sr_ready) pf_sr = pf_sr + 1;
	if (!fb.sr_ready) hs[0]++;
	else case (fb.es)
	0: if ((fb.dn0 || fb.dn1)) hs[5]++; else if (fb.pf_go) hs[1]++; else if (fb.ne && fb.aok) begin if (fb.wq[39]) hs[3]++; else hs[2]++; end
	   else if (fb.ne) hs[4]++; else if (fb.rd_busy || fb.need0 || fb.need1) hs[6]++; else hs[7]++;
	3: hs[8]++; 7: hs[9]++; 5, 6: hs[10]++; 1, 2: hs[11]++; 4: hs[12]++;
	endcase
end

// ---------------------------------------------------------------- the game's side: FBCR 3 / 2 at VBlank-OUT
reg vt_q = 1'b1; reg odd = 1'b0;
always @(posedge clk_sys) if (rst_n && dce_r) begin
	vt_q <= vtim_n;
	if (vtim_n && !vt_q) begin reg_write(6'h02, odd ? 16'h0002 : 16'h0003); odd <= !odd; end
end

// ---------------------------------------------------------------- start
reg [15:0] vimg [0:262143];
string vpath;
integer i, f, c1, c2;
initial begin
	if (!$value$plusargs("LISTS=%d", lists)) lists = 4;
	if (!$value$plusargs("VRAM=%s", vpath)) begin $display("FAIL: +VRAM=<file> missing"); $finish; end
	f = $fopen(vpath, "rb");
	if (f == 0) begin $display("FAIL: cannot open %s", vpath); $finish; end
	for (i = 0; i < 262144; i++) begin c1 = $fgetc(f); c2 = $fgetc(f); vimg[i] = {c1[7:0], c2[7:0]}; end
	$fclose(f);
	for (i = 0; i < 262144; i++) ps1.mdl.mem[i] = vimg[i];
	rst = 1'b1; rst_n = 1'b0;
	repeat (16) @(posedge clk_sys);
	rst <= 1'b0; rst_n <= 1'b1;
	repeat (3000) @(posedge clk_sys);            // PSRAM init (20 us) and the SRAM model's first microsecond
	reg_write(6'h00, 16'h0000);                  // TVMR: 16 bit, no rotation
	reg_write(6'h06, 16'h0000);                  // EWDR
	reg_write(6'h08, 16'h0000);                  // EWLR: 0,0
	reg_write(6'h0A, {7'(352 / 8), 9'd223});     // EWRR: 351,223
	reg_write(6'h04, 16'h0002);                  // PTMR: draw at each frame change
	#(64'd2_000_000_000_000);
	$display("FAIL: timeout"); $finish;
end

endmodule
