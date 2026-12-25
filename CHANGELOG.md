# Changelog

All notable changes to this project will be documented in this file.

## [Unreleased]

### Added
- Lesson 16: a release, two connected nodes behind HTTPS, and deployments without a pause
- Lesson 15: pages for long topics and forums, and full-text search
- Lesson 14: roles, moderation and an audit log that cannot be changed
- Lesson 13: notifications about replies, live on every page and by email
- Lesson 12: accounts, sign-in by email link or password, and writing from the browser,
  with limits on sign-in attempts, link emails and posts
- Lesson 11: jobs that are saved with the change, and new topics posted to a chat room
- Lesson 10: the board in PostgreSQL, shared by every node
- Lesson 9: live web pages for forums and topics, with Phoenix LiveView
- Lesson 8: exact post counts, and view counts that are saved in batches
- Lesson 7: who is online, across every connected node
- Lesson 6: events that reach every connected node, and a list of recent activity
- Lesson 5: replies to replies, editing, and deletion that keeps the thread intact
- Lesson 4: supervision, and an ETS table that outlives a crash of the board
- Lesson 3: a process that holds the board and takes one change at a time
- Lesson 2: the board as plain data, with users, forums, topics and replies
- Lesson 1: the project, URL slugs, `mix check` and CI
- The GPL-3.0 license text, which the README had always referred to

### Changed
- PostgreSQL replaced the board server and its ETS table, which lesson 10 removes
- Restarted from plain Elixir and OTP, with Phoenix to follow in lesson 9

### Fixed
- A title that is not valid UTF-8 is now an error instead of a crash

## [2023-04-09] - Original Project

### Added
- Initial Phoenix project setup
- Pow authentication system
- User management with username and bio
- Docker configuration
- Basic project structure

### Changed
- Various debugging attempts and iterations

### Notes
- Original work preserved in `archive/initial-attempt` branch
- 23 commits showing the development journey
- Lessons learned about AI-assisted development

## Project Restart (October 2025)

This project was restarted to:
- Align codebase with tutorial lessons
- Use modern Phoenix patterns
- Provide clean, validated implementation
- Maintain historical context in archive branch

The original work (2023) is preserved in the `archive/initial-attempt` branch for historical reference and learning purposes.
