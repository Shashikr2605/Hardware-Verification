`timescale 1ns/1ps

module traffic_light (
    input wire clk,
    input wire rst_n,
    input wire pedestrian_request,
    input wire emergency_preempt,
    
    // Light encodings: 2'b00 = RED, 2'b01 = GREEN, 2'b10 = YELLOW
    output reg [1:0] ns_light,
    output reg [1:0] ew_light,
    output wire [2:0] state_out
);

    // State Encoding (Binary)
    parameter ALL_RED   = 3'b000;
    parameter NS_GREEN  = 3'b001;
    parameter NS_YELLOW = 3'b010;
    parameter EW_GREEN  = 3'b011;
    parameter EW_YELLOW = 3'b100;
    
    reg [2:0] state, next_state;
    reg [3:0] timer;
    reg reset_timer;
    reg ew_was_last;
    
    assign state_out = state;

    // Track which direction had green last to toggle after ALL_RED
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ew_was_last <= 0;
        end else if (state == NS_GREEN) begin
            ew_was_last <= 0;
        end else if (state == EW_GREEN) begin
            ew_was_last <= 1;
        end
    end
    
    // State machine sequential logic
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= ALL_RED;
            timer <= 0;
        end else begin
            if (emergency_preempt) begin
                state <= ALL_RED;
                timer <= 0;
            end else begin
                state <= next_state;
                if (reset_timer)
                    timer <= 0;
                else
                    timer <= timer + 1;
            end
        end
    end
    
    // Next state logic
    always @(*) begin
        next_state = state;
        reset_timer = 0;
        
        case (state)
            ALL_RED: begin
                // Safety buffer wait for 2 cycles
                if (timer >= 2 && !emergency_preempt) begin
                    if (ew_was_last)
                        next_state = NS_GREEN;
                    else
                        next_state = EW_GREEN;
                    reset_timer = 1;
                end
            end
            
            NS_GREEN: begin
                if (timer >= 5 || pedestrian_request) begin
                    next_state = NS_YELLOW;
                    reset_timer = 1;
                end
            end
            
            NS_YELLOW: begin
                if (timer >= 2) begin
                    next_state = ALL_RED; // Go to ALL_RED buffer before EW_GREEN
                    reset_timer = 1;
                end
            end
            
            EW_GREEN: begin
                if (timer >= 5 || pedestrian_request) begin
                    next_state = EW_YELLOW;
                    reset_timer = 1;
                end
            end
            
            EW_YELLOW: begin
                if (timer >= 2) begin
                    next_state = ALL_RED; // Go to ALL_RED buffer before NS_GREEN
                    reset_timer = 1;
                end
            end
            
            default: next_state = ALL_RED;
        endcase
    end
    
    // Output logic
    always @(*) begin
        ns_light = 2'b00; // default RED
        ew_light = 2'b00; // default RED
        
        case (state)
            NS_GREEN:  ns_light = 2'b01;
            NS_YELLOW: ns_light = 2'b10;
            EW_GREEN:  ew_light = 2'b01;
            EW_YELLOW: ew_light = 2'b10;
            // ALL_RED keeps both RED (00)
            default: begin
                ns_light = 2'b00;
                ew_light = 2'b00;
            end
        endcase
    end
endmodule
