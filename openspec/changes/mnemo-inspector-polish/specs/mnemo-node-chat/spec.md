## ADDED Requirements

### Requirement: A human node's chat names who decides

The chat of a `human` node SHALL say that no agent runs the step and a person decides it, and SHALL
show the pending question when the inbox holds one for the shown step run.

#### Scenario: A human gate with a question

- **WHEN** the person opens a waiting `human` node whose inbox holds a question
- **THEN** the chat says "No agent runs this step: a person decides it" and shows the question
