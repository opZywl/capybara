# Gitignore templates

Copy only the blocks that match the project. Keep exceptions narrow and documented.

## Universal safety

```gitignore
# env/secrets
.env
.env.*
!.env.example

# logs
logs/
*.log

# local/temp/cache
tmp/
temp/
.cache/
.local/
.capybara/

# user/generated uploads
uploads/
storage/
public/uploads/

# OS/editor
.DS_Store
Thumbs.db
.idea/
.vscode/
*.swp
*.swo
```

## Node / Next / Vite / Turborepo

```gitignore
node_modules/
.pnp.*
.yarn/*
!.yarn/patches
!.yarn/plugins
!.yarn/releases
!.yarn/sdks
!.yarn/versions

.next/
.nuxt/
.output/
.vercel/
.turbo/
dist/
build/
out/
coverage/
playwright-report/
test-results/
```

## Python

```gitignore
__pycache__/
*.py[cod]
.pytest_cache/
.mypy_cache/
.ruff_cache/
.tox/
.nox/
.venv/
venv/
env/
htmlcov/
dist/
build/
*.egg-info/
```

## Rust / Tauri

```gitignore
target/
**/target/
src-tauri/target/
*.rs.bk
```

## Go

```gitignore
bin/
*.test
*.out
vendor/
```

Only ignore `vendor/` when dependencies are not intentionally vendored.

## Java / Gradle / Maven

```gitignore
.gradle/
build/
target/
out/
*.class
```

## PHP / Composer

```gitignore
vendor/
.phpunit.result.cache
```

Only ignore `vendor/` when dependencies are not intentionally vendored.

## Docker / local infrastructure

```gitignore
.docker-data/
docker-data/
data/
*.sqlite
*.sqlite3
*.db
*.dump
```

Do not ignore production migration files or seed files that are source code.

## Desktop / mobile outputs

```gitignore
release/
releases/
*.exe
*.msi
*.dmg
*.AppImage
android/app/build/
ios/Pods/
ios/build/
```

Do not ignore checked-in installers if the repo intentionally publishes binaries from git.
