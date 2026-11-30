# State Machine Diagram

Lifecycles of a Booking (PENDING → PAID → ONBOARD → COMPLETED, or CANCELLED) and of an Auto (Offline ↔ Idle ↔ EnRoute).

![State Machine Diagram](state-machine.png)

- Source: [`state-machine.puml`](state-machine.puml) (PlantUML)
- Vector: [`state-machine.svg`](state-machine.svg)

Re-render: `java -jar plantuml.jar -tpng -tsvg state-machine.puml`
