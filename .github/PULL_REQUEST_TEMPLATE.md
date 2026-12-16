## Summary
<!-- What does this PR change and why? -->

## Related Issue
<!-- Closes #... -->

## Type of Change
- [ ] Feature (`feat`)
- [ ] Bug fix (`fix`)
- [ ] Documentation (`docs`)
- [ ] Refactor / Tests (`refactor` / `test`)

## Safety & Privacy Checklist
- [ ] Does not mutate `Photos.sqlite` directly (remains read-only)
- [ ] Does not auto-delete user media (uses safe album staging)
- [ ] Does not force bulk iCloud downloads without explicit user action
- [ ] No API keys, `.db` caches, or personal media committed

## Verification
- [ ] Backend unit tests pass (`PYTHONPATH=src .venv/bin/python -m unittest discover -s tests -v`)
- [ ] Frontend static analysis & tests pass (`flutter analyze && flutter test`)
- [ ] Checked Light and Dark themes in Flutter Web (if UI changed)
