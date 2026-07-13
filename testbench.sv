`timescale 1ns/1ps

module testbench;
    reg clk;
    reg rst_n;
    reg pedestrian_request;
    reg emergency_preempt;
    
    wire [1:0] ns_light;
    wire [1:0] ew_light;
    wire [2:0] state;
    
    // Instantiate DUT
    traffic_light dut (
        .clk(clk),
        .rst_n(rst_n),
        .pedestrian_request(pedestrian_request),
        .emergency_preempt(emergency_preempt),
        .ns_light(ns_light),
        .ew_light(ew_light),
        .state_out(state)
    );
    
    // Clock generation
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end
    
    // --- Emulating SystemVerilog Constrained Random in iverilog subset ---
    // In full SystemVerilog, we would use a class with 'rand' variables and 'constraint' blocks.
    // For iverilog compatibility, we use $random or $urandom to achieve similar randomized stimulus.
    
    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, testbench);
        
        // Initialize
        rst_n = 0;
        pedestrian_request = 0;
        emergency_preempt = 0;
        
        #20 rst_n = 1;
        
        // Emulated constrained random stimulus over 100 cycles
        repeat (100) begin
            @(posedge clk);
            // 10% chance of pedestrian request
            pedestrian_request = ($random % 100 < 10) ? 1 : 0;
            // 5% chance of emergency preempt, but hold it for a random duration if triggered
            if ($random % 100 < 5) begin
                emergency_preempt = 1;
                repeat (($random % 5) + 3) @(posedge clk); // Hold for 3-7 cycles
                emergency_preempt = 0;
            end
        end
        
        // End simulation and report coverage
        #50;
        report_coverage();
        $finish;
    end
    
    // --- Logging for Dashboard ---
    // Log state + timestamp per cycle
    reg [8*10:1] state_name;
    always @(*) begin
        case (state)
            3'b000: state_name = "ALL_RED";
            3'b001: state_name = "NS_GREEN";
            3'b010: state_name = "NS_YELLOW";
            3'b011: state_name = "EW_GREEN";
            3'b100: state_name = "EW_YELLOW";
            default: state_name = "UNKNOWN";
        endcase
    end
    
    always @(posedge clk) begin
        if (rst_n) begin
            $display("LOG: TIME=%0t STATE=%0s", $time, state_name);
        end
    end
    
    // --- Emulating SystemVerilog Assertions (SVA) ---
    // Full SVA: assert property (@(posedge clk) !(ns_light == 2'b01 && ew_light == 2'b01));
    // Emulated SVA:
    always @(posedge clk) begin
        if (rst_n) begin
            if (ns_light == 2'b01 && ew_light == 2'b01) begin
                $display("LOG: ASSERTION_FAIL TIME=%0t CHECK=MUTUAL_EXCLUSION_GREEN", $time);
            end else begin
                $display("LOG: ASSERTION_PASS TIME=%0t CHECK=MUTUAL_EXCLUSION_GREEN", $time);
            end
        end
    end
    
    // Full SVA: assert property (@(posedge clk) $rose(emergency_preempt) |-> ##[1:2] state == ALL_RED);
    // Emulated SVA:
    reg [2:0] preempt_timer;
    always @(posedge clk) begin
        if (!rst_n) begin
            preempt_timer <= 0;
        end else begin
            if (emergency_preempt && state != 3'b000) begin
                preempt_timer <= preempt_timer + 1;
                if (preempt_timer >= 2) begin
                     $display("LOG: ASSERTION_FAIL TIME=%0t CHECK=EMERGENCY_PREEMPT_LATENCY", $time);
                end
            end else if (!emergency_preempt) begin
                preempt_timer <= 0;
                if (state_name != "UNKNOWN") // Just to log passes on normal cycles
                     $display("LOG: ASSERTION_PASS TIME=%0t CHECK=EMERGENCY_PREEMPT_LATENCY", $time);
            end else if (emergency_preempt && state == 3'b000) begin
                // Passed latency check
                $display("LOG: ASSERTION_PASS TIME=%0t CHECK=EMERGENCY_PREEMPT_LATENCY", $time);
            end
        end
    end
    
    // --- Emulating SystemVerilog Functional Coverage ---
    // Full SV: covergroup cg @(posedge clk); coverpoint state; endgroup
    // Emulated tracking:
    reg cov_all_red, cov_ns_g, cov_ns_y, cov_ew_g, cov_ew_y;
    
    always @(posedge clk) begin
        if (rst_n) begin
            case(state)
                3'b000: cov_all_red = 1;
                3'b001: cov_ns_g = 1;
                3'b010: cov_ns_y = 1;
                3'b011: cov_ew_g = 1;
                3'b100: cov_ew_y = 1;
            endcase
        end
    end
    
    task report_coverage;
        integer states_hit;
        integer total_states;
        integer percentage;
        begin
            states_hit = cov_all_red + cov_ns_g + cov_ns_y + cov_ew_g + cov_ew_y;
            total_states = 5;
            percentage = (states_hit * 100) / total_states;
            $display("LOG: COVERAGE_SUMMARY PERCENT=%0d", percentage);
        end
    endtask

endmodule
