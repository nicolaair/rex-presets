# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- `agent_worktree` opens a Git worktree in a new tab and runs the selected agent in its shell.
- `attention_next` visits unseen panes first with the optional attention tracker, available via `brew services start rex-presets`.
- `states` and `state_dir` configure the attention cycle and tracker directory. `select_delay` configures the time all three presets wait before asking the app to switch tabs.

### Changed

- Required Rex API failures now fail the action and name the failing method.
- Tab-opening and attention actions complete their server-side focus change even when no client is available.
