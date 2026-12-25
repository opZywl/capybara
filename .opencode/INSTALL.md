# Installing Capybara for OpenCode

Add this repository to the `plugin` array in your `opencode.json`:

```json
{
  "plugin": ["C:/Users/<you>/capybara"]
}
```

Restart OpenCode. The plugin registers the Capybara skills from `skills/` and injects the `capybara-using-capybara` bootstrap context at the start of the session.

If you move this repository, update the path above.
