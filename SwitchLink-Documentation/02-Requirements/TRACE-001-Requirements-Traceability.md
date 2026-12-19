# TRACE-001 — Requirements Traceability

| Field | Value |
|---|---|
| Document ID | TRACE-001 |
| Version | 1.0-draft |
| Status | Draft — generated from SRS-001 and TST-001 |
| Validation status | Coverage by documents and test cases only; **no requirement is verified** (no hardware or PoC results yet) |
| Related | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) |

Status legend: **Specified** = fully specified, awaiting implementation/test; **Conditional** = depends on an unconfirmed fact; **Pending PoC** = cannot be committed until the named PoC passes. Roadmap phases P0–P10: see ROADMAP-001 (../07-Operations/ROADMAP-001-Development-Roadmap.md). Test cases: see [TST-001](../06-Engineering/TST-001-Testing-Strategy.md).

## 1. Functional requirements

| Requirement | Subsystem | Documents | ADR | Test case | Phase | Status |
|---|---|---|---|---|---|---|
| FR-BT-001 | Bluetooth | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-003, ADR-008 | TC-BT-001 | P1, P2 | Specified |
| FR-BT-002 | Bluetooth | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-003, ADR-008 | TC-BT-002 | P1, P2 | Conditional |
| FR-BT-003 | Bluetooth | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-003, ADR-008 | TC-BT-003 | P1, P2 | Conditional |
| FR-BT-004 | Bluetooth | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-003, ADR-008 | TC-BT-004 | P1, P2 | Pending PoC |
| FR-BT-005 | Bluetooth | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-003, ADR-008 | TC-BT-005 | P1, P2 | Conditional |
| FR-BT-006 | Bluetooth | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-003, ADR-008 | TC-BT-006 | P1, P2 | Conditional |
| FR-BT-007 | Bluetooth | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-003, ADR-008 | TC-BT-007 | P1, P2 | Conditional |
| FR-BT-008 | Bluetooth | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-003, ADR-008 | TC-BT-008 | P1, P2 | Specified |
| FR-BT-009 | Bluetooth | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-003, ADR-008 | TC-BT-009 | P1, P2 | Pending PoC |
| FR-BT-010 | Bluetooth | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-003, ADR-008 | TC-BT-010 | P1, P2 | Specified |
| FR-BT-011 | Bluetooth | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-003, ADR-008 | TC-BT-011 | P1, P2 | Specified |
| FR-BT-012 | Bluetooth | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-003, ADR-008 | TC-BT-012 | P1, P2 | Specified |
| FR-DV-001 | Device | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-005 | TC-DV-001 | P2, P8 | Conditional |
| FR-DV-002 | Device | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-005 | TC-DV-002 | P2, P8 | Conditional |
| FR-DV-003 | Device | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-005 | TC-DV-003 | P2, P8 | Conditional |
| FR-DV-004 | Device | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-005 | TC-DV-004 | P2, P8 | Conditional |
| FR-DV-005 | Device | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-005 | TC-DV-005 | P2, P8 | Specified |
| FR-DV-006 | Device | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-005 | TC-DV-006 | P2, P8 | Specified |
| FR-DV-007 | Device | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-005 | TC-DV-007 | P2, P8 | Specified |
| FR-HA-001 | Haptics | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) | ADR-008 | TC-HA-001 | P6 | Pending PoC |
| FR-HA-002 | Haptics | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) | ADR-008 | TC-HA-002 | P6 | Pending PoC |
| FR-HA-003 | Haptics | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) | ADR-008 | TC-HA-003 | P6 | Conditional |
| FR-HA-004 | Haptics | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) | ADR-008 | TC-HA-004 | P6 | Pending PoC |
| FR-HA-005 | Haptics | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) | ADR-008 | TC-HA-005 | P6 | Specified |
| FR-HA-006 | Haptics | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) | ADR-008 | TC-HA-006 | P6 | Pending PoC |
| FR-HA-007 | Haptics | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) | ADR-008 | TC-HA-007 | P6 | Specified |
| FR-HA-008 | Haptics | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) | ADR-008 | TC-HA-008 | P6 | Specified |
| FR-HA-009 | Haptics | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) | ADR-008 | TC-HA-009 | P6 | Specified |
| FR-HA-010 | Haptics | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) | ADR-008 | TC-HA-010 | P6 | Specified |
| FR-IN-001 | Input | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-008, ADR-009 | TC-IN-001 | P4 | Conditional |
| FR-IN-002 | Input | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-008, ADR-009 | TC-IN-002 | P4 | Conditional |
| FR-IN-003 | Input | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-008, ADR-009 | TC-IN-003 | P4 | Conditional |
| FR-IN-004 | Input | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-008, ADR-009 | TC-IN-004 | P4 | Conditional |
| FR-IN-005 | Input | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-008, ADR-009 | TC-IN-005 | P4 | Specified |
| FR-IN-006 | Input | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-008, ADR-009 | TC-IN-006 | P4 | Specified |
| FR-IN-007 | Input | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-008, ADR-009 | TC-IN-007 | P4 | Specified |
| FR-IN-008 | Input | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-008, ADR-009 | TC-IN-008 | P4 | Specified |
| FR-IN-009 | Input | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-008, ADR-009 | TC-IN-009 | P4 | Specified |
| FR-IN-010 | Input | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-008, ADR-009 | TC-IN-010 | P4 | Specified |
| FR-IN-011 | Input | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-008, ADR-009 | TC-IN-011 | P4 | Specified |
| FR-IN-012 | Input | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-008, ADR-009 | TC-IN-012 | P4 | Specified |
| FR-MO-001 | Motion | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-004, ADR-008 | TC-MO-001 | P5 | Pending PoC |
| FR-MO-002 | Motion | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-004, ADR-008 | TC-MO-002 | P5 | Pending PoC |
| FR-MO-003 | Motion | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-004, ADR-008 | TC-MO-003 | P5 | Pending PoC |
| FR-MO-004 | Motion | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-004, ADR-008 | TC-MO-004 | P5 | Specified |
| FR-MO-005 | Motion | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-004, ADR-008 | TC-MO-005 | P5 | Specified |
| FR-MO-006 | Motion | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-004, ADR-008 | TC-MO-006 | P5 | Pending PoC |
| FR-MO-007 | Motion | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-004, ADR-008 | TC-MO-007 | P5 | Specified |
| FR-MO-008 | Motion | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-004, ADR-008 | TC-MO-008 | P5 | Specified |
| FR-MO-009 | Motion | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-004, ADR-008 | TC-MO-009 | P5 | Conditional |
| FR-MO-010 | Motion | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-004, ADR-008 | TC-MO-010 | P5 | Specified |
| FR-PF-001 | Profiles | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md) | ADR-005, ADR-009 | TC-PF-001 | P8 | Specified |
| FR-PF-002 | Profiles | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md) | ADR-005, ADR-009 | TC-PF-002 | P8 | Specified |
| FR-PF-003 | Profiles | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md) | ADR-005, ADR-009 | TC-PF-003 | P8 | Specified |
| FR-PF-004 | Profiles | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md) | ADR-005, ADR-009 | TC-PF-004 | P8 | Specified |
| FR-PF-005 | Profiles | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md) | ADR-005, ADR-009 | TC-PF-005 | P8 | Specified |
| FR-PF-006 | Profiles | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md) | ADR-005, ADR-009 | TC-PF-006 | P8 | Specified |
| FR-PF-007 | Profiles | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md) | ADR-005, ADR-009 | TC-PF-007 | P8 | Specified |
| FR-PF-008 | Profiles | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md) | ADR-005, ADR-009 | TC-PF-008 | P8 | Specified |
| FR-PR-001 | Protocol | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) | ADR-003, ADR-008 | TC-PR-001 | P3 | Pending PoC |
| FR-PR-002 | Protocol | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) | ADR-003, ADR-008 | TC-PR-002 | P3 | Conditional |
| FR-PR-003 | Protocol | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) | ADR-003, ADR-008 | TC-PR-003 | P3 | Conditional |
| FR-PR-004 | Protocol | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) | ADR-003, ADR-008 | TC-PR-004 | P3 | Conditional |
| FR-PR-005 | Protocol | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) | ADR-003, ADR-008 | TC-PR-005 | P3 | Conditional |
| FR-PR-006 | Protocol | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) | ADR-003, ADR-008 | TC-PR-006 | P3 | Specified |
| FR-PR-007 | Protocol | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) | ADR-003, ADR-008 | TC-PR-007 | P3 | Specified |
| FR-PR-008 | Protocol | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) | ADR-003, ADR-008 | TC-PR-008 | P3 | Conditional |
| FR-PR-009 | Protocol | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) | ADR-003, ADR-008 | TC-PR-009 | P3 | Specified |
| FR-PR-010 | Protocol | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) | ADR-003, ADR-008 | TC-PR-010 | P3 | Specified |
| FR-VH-001 | Virtual HID | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | ADR-006, ADR-007, ADR-010 | TC-VH-001 | P7 | Pending PoC |
| FR-VH-002 | Virtual HID | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | ADR-006, ADR-007, ADR-010 | TC-VH-002 | P7 | Pending PoC |
| FR-VH-003 | Virtual HID | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | ADR-006, ADR-007, ADR-010 | TC-VH-003 | P7 | Pending PoC |
| FR-VH-004 | Virtual HID | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | ADR-006, ADR-007, ADR-010 | TC-VH-004 | P7 | Pending PoC |
| FR-VH-005 | Virtual HID | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | ADR-006, ADR-007, ADR-010 | TC-VH-005 | P7 | Specified |
| FR-VH-006 | Virtual HID | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | ADR-006, ADR-007, ADR-010 | TC-VH-006 | P7 | Specified |
| FR-VH-007 | Virtual HID | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | ADR-006, ADR-007, ADR-010 | TC-VH-007 | P7 | Pending PoC |
| FR-VH-008 | Virtual HID | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | ADR-006, ADR-007, ADR-010 | TC-VH-008 | P7 | Conditional |
| FR-VH-009 | Virtual HID | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | ADR-006, ADR-007, ADR-010 | TC-VH-009 | P7 | Pending PoC |
| FR-VH-010 | Virtual HID | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | ADR-006, ADR-007, ADR-010 | TC-VH-010 | P7 | Pending PoC |
| FR-VH-011 | Virtual HID | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | ADR-006, ADR-007, ADR-010 | TC-VH-011 | P7 | Conditional |
| FR-VH-012 | Virtual HID | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | ADR-006, ADR-007, ADR-010 | TC-VH-012 | P7 | Pending PoC |

## 2. Non-functional requirements

| Requirement | Subsystem | Documents | ADR | Test case | Phase | Status |
|---|---|---|---|---|---|---|
| NFR-001 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) | ADR-001, ADR-002 | TC-NFR-001 | P9, P10 | Target / Constraint (unverified) |
| NFR-002 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [REL-001](../07-Operations/REL-001-Release-and-Distribution.md) | ADR-006 | TC-NFR-002 | P9, P10 | Target / Constraint (unverified) |
| NFR-003 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md), [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md) | ADR-002, ADR-004 | TC-NFR-003 | P9, P10 | Target / Constraint (unverified) |
| NFR-004 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-004, ADR-008 | TC-NFR-004 | P9, P10 | Target / Constraint (unverified) |
| NFR-005 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md) | ADR-007, ADR-008 | TC-NFR-005 | P9, P10 | Target / Constraint (unverified) |
| NFR-006 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [SDD-001](../01-Architecture/SDD-001-System-Architecture.md) | ADR-003 | TC-NFR-006 | P9, P10 | Target / Constraint (unverified) |
| NFR-007 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md), [SDD-001](../01-Architecture/SDD-001-System-Architecture.md) | ADR-004 | TC-NFR-007 | P9, P10 | Target / Constraint (unverified) |
| NFR-008 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md) | ADR-004 | TC-NFR-008 | P9, P10 | Target / Constraint (unverified) |
| NFR-009 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md) | ADR-010 | TC-NFR-009 | P9, P10 | Target / Constraint (unverified) |
| NFR-010 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [API-001](../05-Application/API-001-Internal-Interfaces.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | ADR-008 | TC-NFR-010 | P9, P10 | Target / Constraint (unverified) |
| NFR-011 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) | ADR-007 | TC-NFR-011 | P9, P10 | Target / Constraint (unverified) |
| NFR-012 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md) | ADR-004 | TC-NFR-012 | P9, P10 | Target / Constraint (unverified) |
| NFR-013 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md) | ADR-001 | TC-NFR-013 | P9, P10 | Target / Constraint (unverified) |
| NFR-014 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [SDD-001](../01-Architecture/SDD-001-System-Architecture.md) | ADR-004 | TC-NFR-014 | P9, P10 | Target / Constraint (unverified) |
| NFR-015 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md), [REL-001](../07-Operations/REL-001-Release-and-Distribution.md) | ADR-010 | TC-NFR-015 | P9, P10 | Target / Constraint (unverified) |
| NFR-016 | Cross-cutting | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md), [REL-001](../07-Operations/REL-001-Release-and-Distribution.md) | ADR-001, ADR-010 | TC-NFR-016 | P9, P10 | Target / Constraint (unverified) |

## 3. Product acceptance criteria

| Criterion | Related FR | Test case | Phase | Status |
|---|---|---|---|---|
| AC-01 | FR-BT-001..008 | TC-AC-01 | P9, P10 | Not verified |
| AC-02 | FR-PR-001..007 | TC-AC-02 | P9, P10 | Not verified |
| AC-03 | FR-IN-001, FR-IN-011 | TC-AC-03 | P9, P10 | Not verified |
| AC-04 | FR-IN-002/003 | TC-AC-04 | P9, P10 | Not verified |
| AC-05 | FR-IN-004..007 | TC-AC-05 | P9, P10 | Not verified |
| AC-06 | FR-MO-001..009 | TC-AC-06 | P9, P10 | Not verified |
| AC-07 | FR-HA-001..010 | TC-AC-07 | P9, P10 | Not verified |
| AC-08 | FR-DV-001/002 | TC-AC-08 | P9, P10 | Not verified |
| AC-09 | FR-VH-001..005 | TC-AC-09 | P9, P10 | Not verified |
| AC-10 | FR-VH-009 | TC-AC-10 | P9, P10 | Not verified |
| AC-11 | FR-VH-010 | TC-AC-11 | P9, P10 | Not verified |
| AC-12 | FR-PF-001..008 | TC-AC-12 | P9, P10 | Not verified |
| AC-13 | FR-BT-009, NFR-006 | TC-AC-13 | P9, P10 | Not verified |
| AC-14 | FR-VH-012, NFR-011 | TC-AC-14 | P9, P10 | Not verified |
| AC-15 | NFR-008 | TC-AC-15 | P9, P10 | Not verified |
| AC-16 | FR-BT-012, FR-DV-005/006, NFR-010 | TC-AC-16 | P9, P10 | Not verified |
| AC-17 | NFR-015 | TC-AC-17 | P9, P10 | Not verified |
| AC-18 | NFR-001, NFR-016 | TC-AC-18 | P9, P10 | Not verified |

## 4. Coverage check

- Functional requirements traced: 81; NFRs: 16; ACs: 18.
- Every row has a document, a test case ID defined in [TST-001](../06-Engineering/TST-001-Testing-Strategy.md) and a roadmap phase. Re-run the generation script check (see README) after any SRS change.

## 5. Revision History

| Version | Date | Change |
|---|---|---|
| 1.0-draft | 2026-12-19 | Initial generation from SRS-001 |
