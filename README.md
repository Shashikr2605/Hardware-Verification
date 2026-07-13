# 🚦 Hardware Verification Dashboard

A full-stack **hardware verification demonstration project** that implements a **4-way Traffic Light Controller** in Verilog and verifies it using industry-standard techniques — constrained random stimuli, SVA-style assertions, and functional coverage — visualised through a live Python/Flask web dashboard.

> Built as a technical interview preparation project covering RTL design, SystemVerilog verification concepts, and FSM analysis.

---

## 📸 Features

| Feature | Description |
|---|---|
| **RTL Design** | 4-way traffic light FSM in Verilog (`traffic_light.v`) |
| **Testbench** | SystemVerilog-style testbench with random stimulus, assertions, and coverage (`testbench.sv`) |
| **Live Dashboard** | Flask web app visualising FSM states, assertion results, and functional coverage |
| **Dual Engine** | Automatically uses **Icarus Verilog** if installed, falls back to a **Python FSM simulation** |
| **Constrained Random** | 10% pedestrian request probability, 5% emergency preempt probability |
| **Functional Coverage** | Tracks all 5 FSM states: `ALL_RED`, `NS_GREEN`, `NS_YELLOW`, `EW_GREEN`, `EW_YELLOW` |
| **SVA Assertions** | Mutual exclusion check + Emergency preempt latency check |

---

## 🗂️ Project Structure

```
HardwareVerification/
├── traffic_light.v      # RTL: 4-way traffic light FSM (Verilog)
├── testbench.sv         # Verification: constrained random + assertions + coverage
├── app.py               # Flask backend: runs simulation, parses logs, serves API
├── templates/
│   └── index.html       # Frontend: live intersection visualiser + event log
└── README.md
```

---

## 🧠 Verification Concepts Covered

### 1. Constrained Random Verification (CRV)
The testbench applies randomised stimulus at each clock edge:
- **Pedestrian request**: 10% probability per cycle
- **Emergency preempt**: 5% probability, held for 3–7 cycles

In full SystemVerilog this uses `rand` class variables with `constraint` blocks. The testbench emulates this with `$random` for Icarus Verilog compatibility (and Python's `random` module in the fallback sim).

### 2. SystemVerilog Assertions (SVA)
Two assertions are checked every clock cycle:

| Assertion | Check |
|---|---|
| `MUTUAL_EXCLUSION_GREEN` | NS and EW can never both be green simultaneously |
| `EMERGENCY_PREEMPT_LATENCY` | Emergency signal must force `ALL_RED` within 2 clock cycles |

Full SVA syntax (reference):
```systemverilog
assert property (@(posedge clk) !(ns_light == GREEN && ew_light == GREEN));
assert property (@(posedge clk) $rose(emergency_preempt) |-> ##[1:2] state == ALL_RED);
```

### 3. Functional Coverage
Coverage bins track which FSM states have been visited:
```systemverilog
// Full SV:
covergroup cg @(posedge clk);
    coverpoint state;
endgroup
// Coverage % = states_hit / total_states * 100
```

---

## ⚙️ FSM State Diagram

```
          ┌──────────────────────────────────────────────────────┐
          │              emergency_preempt = 1 (any state)       │
          ▼                                                       │
       ALL_RED ──(timer≥2, !ew_was_last)──► EW_GREEN            │
          │                                    │                  │
   (timer≥2, ew_was_last)              (timer≥5 or ped_req)     │
          │                                    ▼                  │
          ▼                               EW_YELLOW              │
       NS_GREEN                               │                  │
          │                            (timer≥2)                │
   (timer≥5 or ped_req)                      │                  │
          │                                   └──────► ALL_RED ──┘
          ▼
       NS_YELLOW
          │
       (timer≥2)
          │
          └──────────────────────────────────► ALL_RED
```

**Light Encoding:**
- `2'b00` = 🔴 RED
- `2'b01` = 🟢 GREEN
- `2'b10` = 🟡 YELLOW

---

## 🚀 Getting Started

### Prerequisites

- **Python 3.8+** with pip
- **Flask** (`pip install flask`)
- *(Optional)* **Icarus Verilog** — for real RTL simulation (see below)

### Run the Dashboard

```bash
# 1. Clone the repo
git clone https://github.com/<your-username>/HardwareVerification.git
cd HardwareVerification

# 2. Install Flask
pip install flask

# 3. Start the dashboard
python app.py

# 4. Open in browser
# http://127.0.0.1:5000
```

Click **▶ Run Simulation** — the dashboard will animate the FSM state transitions, log assertion results, and display functional coverage.

---

### (Optional) Install Icarus Verilog for Real RTL Simulation

Without Icarus Verilog, the dashboard uses a **Python FSM simulation** that mirrors the Verilog design exactly. To enable the real RTL simulation engine:

**Windows (run PowerShell as Administrator):**
```powershell
choco install iverilog -y
```

**macOS:**
```bash
brew install icarus-verilog
```

**Linux (Ubuntu/Debian):**
```bash
sudo apt install iverilog
```

After installation, restart `python app.py` — the engine badge in the header will switch from 🔵 `Python FSM` to 🟢 `Icarus Verilog` automatically.

---

## 🌐 API Endpoints

| Endpoint | Method | Description |
|---|---|---|
| `/` | GET | Serves the dashboard UI |
| `/run` | GET | Runs the simulation, returns parsed events as JSON |
| `/status` | GET | Returns which simulation engine is active |

### `/run` Response Schema
```json
{
  "events": [
    { "type": "state", "time": "30", "state": "NS_GREEN" },
    { "type": "pass",  "time": "30", "check": "MUTUAL_EXCLUSION_GREEN" },
    { "type": "fail",  "time": "90", "check": "EMERGENCY_PREEMPT_LATENCY" }
  ],
  "assertion_passes": 240,
  "assertion_fails": 0,
  "coverage": 100,
  "engine": "python"
}
```

---

## 🛠️ Tech Stack

| Layer | Technology |
|---|---|
| RTL Design | Verilog (IEEE 1364-2001) |
| Testbench | SystemVerilog (Icarus Verilog compatible subset) |
| Backend | Python 3, Flask |
| Frontend | Vanilla HTML/CSS/JS |
| Simulator | Icarus Verilog (`iverilog` + `vvp`) / Python FSM fallback |

---

## 📄 License

MIT License — feel free to use this for learning, interviews, or portfolio projects.
