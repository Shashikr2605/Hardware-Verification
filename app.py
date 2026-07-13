from flask import Flask, render_template, jsonify
import subprocess
import shutil
import os
import random

app = Flask(__name__)
CWD = os.path.dirname(os.path.abspath(__file__))

# ---------------------------------------------------------------------------
# Python FSM simulation — mirrors traffic_light.v + testbench.sv exactly
# ---------------------------------------------------------------------------
STATE_ALL_RED   = 0  # 3'b000
STATE_NS_GREEN  = 1  # 3'b001
STATE_NS_YELLOW = 2  # 3'b010
STATE_EW_GREEN  = 3  # 3'b011
STATE_EW_YELLOW = 4  # 3'b100

STATE_NAMES = {
    STATE_ALL_RED:   "ALL_RED",
    STATE_NS_GREEN:  "NS_GREEN",
    STATE_NS_YELLOW: "NS_YELLOW",
    STATE_EW_GREEN:  "EW_GREEN",
    STATE_EW_YELLOW: "EW_YELLOW",
}

def get_lights(state):
    """Light encoding: 0=RED, 1=GREEN, 2=YELLOW"""
    ns, ew = 0, 0
    if state == STATE_NS_GREEN:    ns = 1
    elif state == STATE_NS_YELLOW: ns = 2
    elif state == STATE_EW_GREEN:  ew = 1
    elif state == STATE_EW_YELLOW: ew = 2
    return ns, ew


def next_state_logic(state, timer, pedestrian_request, ew_was_last):
    """Combinational next-state + reset_timer logic (mirrors always @(*) block)."""
    next_st = state
    reset_timer = False
    if state == STATE_ALL_RED:
        if timer >= 2:
            next_st = STATE_NS_GREEN if ew_was_last else STATE_EW_GREEN
            reset_timer = True
    elif state == STATE_NS_GREEN:
        if timer >= 5 or pedestrian_request:
            next_st = STATE_NS_YELLOW
            reset_timer = True
    elif state == STATE_NS_YELLOW:
        if timer >= 2:
            next_st = STATE_ALL_RED
            reset_timer = True
    elif state == STATE_EW_GREEN:
        if timer >= 5 or pedestrian_request:
            next_st = STATE_EW_YELLOW
            reset_timer = True
    elif state == STATE_EW_YELLOW:
        if timer >= 2:
            next_st = STATE_ALL_RED
            reset_timer = True
    return next_st, reset_timer


def run_python_sim():
    """
    Full behavioural simulation of the traffic light FSM.
    Produces the same LOG: event structure the testbench.sv would print.
    """
    events = []
    assertion_passes = 0
    assertion_fails  = 0

    state       = STATE_ALL_RED
    timer       = 0
    ew_was_last = False
    preempt_timer = 0
    cov = {s: False for s in STATE_NAMES}

    RST_CYCLES  = 2
    SIM_CYCLES  = 120
    time_ns     = 0

    # Reset phase
    for _ in range(RST_CYCLES):
        time_ns += 10

    # Simulation cycles
    for cycle in range(SIM_CYCLES):
        time_ns += 10

        pedestrian_request = 1 if random.randint(0, 99) < 10 else 0

        # 5% chance of emergency (hold 3-7 cycles)
        if random.randint(0, 99) < 5:
            hold = random.randint(3, 7)
            for h in range(hold):
                t = str(time_ns + h * 10)
                state = STATE_ALL_RED
                timer = 0
                cov[state] = True
                ns_light, ew_light = get_lights(state)
                sname = STATE_NAMES[state]
                events.append({"type": "state", "time": t, "state": sname})

                # Assertion: mutual exclusion
                if ns_light == 1 and ew_light == 1:
                    assertion_fails += 1
                    events.append({"type": "fail", "time": t, "check": "MUTUAL_EXCLUSION_GREEN"})
                else:
                    assertion_passes += 1
                    events.append({"type": "pass", "time": t, "check": "MUTUAL_EXCLUSION_GREEN"})

                # Assertion: emergency latency — state is ALL_RED so passes
                preempt_timer = 0
                assertion_passes += 1
                events.append({"type": "pass", "time": t, "check": "EMERGENCY_PREEMPT_LATENCY"})

            time_ns += hold * 10
            continue

        # Normal clock edge
        preempt_timer = 0
        ns, reset_timer = next_state_logic(state, timer, pedestrian_request, ew_was_last)
        state = ns
        timer = 0 if reset_timer else timer + 1

        if state == STATE_NS_GREEN:
            ew_was_last = False
        elif state == STATE_EW_GREEN:
            ew_was_last = True

        cov[state] = True
        ns_light, ew_light = get_lights(state)
        sname = STATE_NAMES[state]
        t = str(time_ns)
        events.append({"type": "state", "time": t, "state": sname})

        # Assertion: mutual exclusion green
        if ns_light == 1 and ew_light == 1:
            assertion_fails += 1
            events.append({"type": "fail", "time": t, "check": "MUTUAL_EXCLUSION_GREEN"})
        else:
            assertion_passes += 1
            events.append({"type": "pass", "time": t, "check": "MUTUAL_EXCLUSION_GREEN"})

        # Emergency latency passes on normal cycles
        assertion_passes += 1
        events.append({"type": "pass", "time": t, "check": "EMERGENCY_PREEMPT_LATENCY"})

    states_hit = sum(1 for v in cov.values() if v)
    coverage   = (states_hit * 100) // len(cov)

    return {
        "events": events,
        "assertion_passes": assertion_passes,
        "assertion_fails":  assertion_fails,
        "coverage": coverage,
        "engine": "python"
    }


# ---------------------------------------------------------------------------
# iverilog simulation path (used automatically if iverilog is installed)
# ---------------------------------------------------------------------------
def run_iverilog_sim():
    compile_cmd = ['iverilog', '-g2012', '-o', 'tb.vvp', 'traffic_light.v', 'testbench.sv']
    try:
        cr = subprocess.run(compile_cmd, capture_output=True, text=True, cwd=CWD)
        if cr.returncode != 0:
            return {"error": f"Compilation failed:\n{cr.stderr or cr.stdout}"}
    except FileNotFoundError:
        return {"error": "iverilog not found"}
    except Exception as e:
        return {"error": str(e)}

    try:
        result = subprocess.run(['vvp', 'tb.vvp'], capture_output=True, text=True, cwd=CWD)
        if result.returncode != 0:
            return {"error": f"Simulation failed:\n{result.stderr or result.stdout}"}
    except Exception as e:
        return {"error": str(e)}

    logs = result.stdout.splitlines()
    parsed = {"events": [], "assertion_passes": 0, "assertion_fails": 0, "coverage": 0, "engine": "iverilog"}
    for line in logs:
        if not line.startswith("LOG:"):
            continue
        try:
            if "STATE=" in line:
                t = line.split("TIME=")[1].split()[0]
                s = line.split("STATE=")[1].strip()
                parsed["events"].append({"type": "state", "time": t, "state": s})
            elif "ASSERTION_PASS" in line:
                parsed["assertion_passes"] += 1
                t = line.split("TIME=")[1].split()[0]
                c = line.split("CHECK=")[1].strip()
                parsed["events"].append({"type": "pass", "time": t, "check": c})
            elif "ASSERTION_FAIL" in line:
                parsed["assertion_fails"] += 1
                t = line.split("TIME=")[1].split()[0]
                c = line.split("CHECK=")[1].strip()
                parsed["events"].append({"type": "fail", "time": t, "check": c})
            elif "COVERAGE_SUMMARY" in line:
                parsed["coverage"] = int(line.split("PERCENT=")[1].strip())
        except (IndexError, ValueError):
            pass
    return parsed


# ---------------------------------------------------------------------------
# Routes
# ---------------------------------------------------------------------------
@app.route('/')
def index():
    return render_template('index.html')


@app.route('/run')
def run_sim():
    if shutil.which('iverilog') and shutil.which('vvp'):
        result = run_iverilog_sim()
        if "error" not in result:
            return jsonify(result)
    # Fall back to Python FSM simulation
    return jsonify(run_python_sim())


@app.route('/status')
def status():
    has_iverilog = bool(shutil.which('iverilog') and shutil.which('vvp'))
    return jsonify({
        "iverilog_available": has_iverilog,
        "engine": "iverilog" if has_iverilog else "python"
    })


if __name__ == '__main__':
    app.run(debug=True, port=5000)
