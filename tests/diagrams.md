# Diagrams

A flowchart:

```mermaid
graph LR
    A[Write Markdown] --> B{Has a diagram?}
    B -->|yes| C[Draw it]
    B -->|no| D[Show text]
```

- In a list:

  ```mermaid
  sequenceDiagram
      Reader->>Viewer: Open file
      Viewer-->>Reader: Rendered document
  ```

```mermaid
classDiagram
    Viewer <|-- Window
    Viewer : +render()
```

```mermaid
stateDiagram-v2
    [*] --> Reading
    Reading --> Editing
    Editing --> [*]
```

```mermaid
pie title Time spent
    "Reading" : 80
    "Editing" : 20
```

```mermaid
gantt
    title Release
    dateFormat YYYY-MM-DD
    section Work
    Build :a1, 2026-01-01, 3d
    Test  :after a1, 2d
```

```mermaid
erDiagram
    DOCUMENT ||--o{ DIAGRAM : contains
```

```mermaid
mindmap
  root((Markdown))
    Text
    Diagrams
```

This one is not valid and stays as code:

```mermaid
this is not a diagram
```

```mermaid
graph TD
    X["<img src='http://127.0.0.1:MDV_PORT/label.png'> escaped label"] --> Y[safe]
```

The end.
