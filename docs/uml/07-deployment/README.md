# Deployment Diagram

Where each artifact runs: the static site and web app on GitHub Pages, the API in a Docker container on Render, the Android APK on phones, and MySQL as the production database option.

![Deployment Diagram](deployment.png)

- Source: [`deployment.puml`](deployment.puml) (PlantUML)
- Vector: [`deployment.svg`](deployment.svg)

Re-render: `java -jar plantuml.jar -tpng -tsvg deployment.puml`
