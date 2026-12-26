// Button map of SMPC_SERV: the firmware's BTN against a model, for the default map (every key combination, both L/R layouts,
// against the logic it replaced) and for random maps. Also the time from a key change to BTN. make -C sim/smpc map
`timescale 1ns/1ps
module tb_map;
	reg CLK = 0; always #5 CLK = ~CLK;
	reg RST_N = 0, CE = 0; reg [3:0] cediv = 0;
	int clk = 0;
	always @(posedge CLK) begin clk <= clk + 1; CE <= cediv == 13; cediv <= cediv == 13 ? 0 : cediv + 1; end
	reg [15:0] k1 = 0, k2 = 0;
	reg [3:0] map [16]; reg [3:0] mq; wire [3:0] ma; wire [17:0] btn;
	always @(posedge CLK) mq <= map[ma];
	reg IRQV_N = 1; int fr = 0;
	always @(posedge CLK) if (CE) begin fr <= fr == 66859 ? 0 : fr + 1; IRQV_N <= fr < 61160; end
	SMPC_SERV dut (.CLK, .RST_N, .CE, .MRES_N(RST_N), .TIME_SET(1'b1), .EXT_RTC(65'd0), .AC(4'h4), .A(6'd0), .DI(8'd0), .DO(),
		.CS_N(1'b1), .RW_N(1'b1), .SRES_N(1'b1), .IRQV_N, .EXL_N(), .MSHRES_N(), .MSHNMI_N(), .SSHRES_N(), .SSHNMI_N(),
		.SYSRES_N(), .SNDRES_N(), .CDRES_N(), .MIRQ_N(), .DOTSEL(), .PDR1I(7'h7F), .PDR1O(), .DDR1(), .PDR2I(7'h7F), .PDR2O(), .DDR2(),
		.KEYS({k2[15:4], 4'd0, k1[15:4], 4'd0}), .MAP_A(ma), .MAP_Q(mq), .BTN(btn));

	// the former core_top logic, as {Start, R, L, Z, Y, X, C, B, A}
	function automatic [8:0] old(input [15:0] k, input lr);
		reg lrs; lrs = k[14] ^ lr;
		old = {k[15], k[9] & lrs | k[11], k[8] & lrs | k[10], k[8] & ~lrs, k[6], k[7], k[9] & ~lrs, k[4], k[5]};
	endfunction
	// sources as the menu defines them
	function automatic [8:0] model(input [15:0] k);
		reg [3:0] src [9]; reg combo; combo = 0;
		for (int b = 0; b < 9; b++) begin
			src[b] = map[4+b];
			if (src[b] == 0) case (b)
				0: src[b] = 5; 1: src[b] = 4; 2: src[b] = map[3][0] ? 3 : 9; 3: src[b] = 7; 4: src[b] = 6;
				5: src[b] = map[3][0] ? 2 : 8; 6: src[b] = map[3][0] ? 8 : 2; 7: src[b] = map[3][0] ? 9 : 3; 8: src[b] = 15;
			endcase
			if (src[b] == 2 || src[b] == 3) combo = 1;
		end
		for (int b = 0; b < 9; b++) begin
			case (src[b])
				1: model[b] = 0;
				2: model[b] = k[14] & k[8];
				3: model[b] = k[14] & k[9];
				8, 9: model[b] = k[src[b]] & ~(combo & k[14]);
				default: model[b] = k[src[b]];
			endcase
			if (map[4+b] == 0 && b == 6) model[b] |= k[10];
			if (map[4+b] == 0 && b == 7) model[b] |= k[11];
		end
	endfunction
	int errs = 0, n = 0, tmax = 0, part = 0;     // +PART=0-3: a quarter of the presses each
	task automatic press(input [15:0] a, input [15:0] b, input bit chkold);
		reg [17:0] e; int t;
		@(posedge CLK); k1 <= a; k2 <= b; @(posedge CLK);
		e = {model(b), model(a)};
		if (chkold && e !== {old(b, map[3][0]), old(a, map[3][0])}) begin errs++; $display("MODEL differs from the former logic %h %h", a, b); end
		t = clk;
		while (btn !== e && clk < t + 200000) @(posedge CLK);
		if (clk - t > tmax) tmax = clk - t;
		if (btn !== e) begin errs++; if (errs < 10) $display("ERR k1=%h k2=%h btn=%h want=%h", a, b, btn, e); end
		repeat (13000) @(posedge CLK);     // BTN must stay
		if (btn !== e) begin errs++; $display("ERR moved k1=%h k2=%h", a, b); end
		n++;
	endtask
	initial begin
		void'($value$plusargs("PART=%d", part)); void'($urandom(32'h5EED + part));
		foreach (map[i]) map[i] = 0;
		repeat (20) @(posedge CLK); RST_N = 1; repeat (100000) @(posedge CLK);
		if (btn !== 0) begin errs++; $display("ERR not idle after reset"); end
		for (int lr = 0; lr < 2; lr++) begin
			map[3] = lr;
			for (int v = part; v < 4096; v += 4) press({v[11:0], 4'd0}, {~v[11:0] ^ 12'h5A5, 4'd0}, 1);
		end
		$display("default map: %0d presses, %0d errors", n, errs);
		for (int r = 0; r < 100; r++) begin
			for (int b = 0; b < 9; b++) map[4+b] = $urandom_range(0, 3) == 0 ? 0 : $urandom_range(0, 15);
			map[3] = $urandom_range(0, 1);
			for (int q = 0; q < 12; q++) press($urandom & 16'hFFF0 & ($urandom | 16'h4300), $urandom & 16'hFFF0, 0);
		end
		$display("MAP %s presses=%0d errors=%0d longest=%0d clk (%0d us)", errs ? "FAIL" : "PASS", n, errs, tmax, tmax / 57);
		$finish;
	end
endmodule
