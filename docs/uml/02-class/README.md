# Class Diagram

The JPA domain model (Student, Driver, Auto, Booking, Location, AuthSession and their enums) and the services that operate on it. Every entity extends BaseEntity, which implements Spring Data's Persistable.

![Class Diagram](class.png)

- Source: [`class.puml`](class.puml) (PlantUML)
- Vector: [`class.svg`](class.svg)

Re-render: `java -jar plantuml.jar -tpng -tsvg class.puml`
