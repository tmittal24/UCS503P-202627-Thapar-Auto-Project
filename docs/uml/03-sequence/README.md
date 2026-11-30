# Sequence Diagram

Booking a shared ride end to end: availability check, pooling or dispatching an auto under a row lock, UPI payment, and the driver starting the ride with the student's OTP.

![Sequence Diagram](sequence.png)

- Source: [`sequence.puml`](sequence.puml) (PlantUML)
- Vector: [`sequence.svg`](sequence.svg)

Re-render: `java -jar plantuml.jar -tpng -tsvg sequence.puml`
