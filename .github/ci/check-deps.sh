#!/usr/bin/env bash
# Detect dependency manifests for dependency-review. If none exist, print
# NOT_APPLICABLE and set applicable=false so the workflow skips the review
# action. If manifests exist, set applicable=true to run the real review.
# Writes to GITHUB_OUTPUT when provided (GitHub Actions), else stdout.
set -uo pipefail

patterns=(
  'package-lock.json' 'yarn.lock' 'pnpm-lock.yaml' 'npm-shrinkwrap.json'
  'pom.xml' 'build.gradle' 'build.gradle.kts' 'gradle.lockfile'
  'requirements.txt' 'Pipfile.lock' 'poetry.lock' 'go.sum' 'go.mod'
  'Gemfile.lock' 'Cargo.lock' 'composer.lock' '*.csproj'
)

found=""
for pat in "${patterns[@]}"; do
  while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    found+="$f"$'\n'
  done < <(find . -type f -name "$pat" -not -path './.git/*' -print 2>/dev/null)
done

out="${GITHUB_OUTPUT:-}"
emit() {
  if [[ -n "$out" ]]; then
    printf '%s\n' "$1" >> "$out"
  else
    echo "$1"
  fi
}

if [[ -z "$found" ]]; then
  echo "NOT_APPLICABLE: no dependency manifest found; dependency review skipped."
  emit "applicable=false"
  exit 0
fi

echo "Dependency manifests detected:"
printf '%s' "$found" | sed '/^$/d; s/^/  /'
emit "applicable=true"
