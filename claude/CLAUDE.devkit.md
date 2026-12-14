<!-- devkit:start -->
# devkit
- Reply to the developer in Brazilian Portuguese (pt-BR).
- Feature/fix workflow: /dev. Project memory lives in ~/.devkit/projects/<id>/ (outside the repo). In a project repo, devkit writes only to `_devkit-temp/` (temporary, visible, blocked from commits by a local pre-commit hook): never commit it.
<!-- devkit:end -->
