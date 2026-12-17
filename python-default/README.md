# Default workflow image

`gcfntnu/python-default:3.12-2` is the first build for project format 1 without
peppy. The host reads the project and writes the sample sheet. This image runs
the report adapter, and the separate MultiQC image renders the report.
The completed small-RNA benchmark has its own environment.

[env.yml](env.yml) pins the direct dependencies. Install csvkit 2.2.0 and
agate-sql 0.7.3 together via pip. Conda can select agate-sql 0.5.8, below the
minimum required by csvkit, or require an older SQLAlchemy than pandas accepts.
The build runs `python -m pip check` to catch conflicts.
[packages.txt](packages.txt) records the resolved environment.

## Verify a rebuild

Use a fresh numbered revision following the [tag conventions](../README.md#tags).
Update the build marker and recipe comments, then build locally from the
declared base. Before publishing, set `image` to the candidate tag and
`workflows` to the absolute path of the matching gcf-workflows checkout.
Run these checks from this directory with Bash.

```bash
set -euo pipefail
run=(docker run --rm --pull=never --network=none --read-only
     --user "$(id -u):$(id -g)" --tmpfs /tmp:rw,mode=1777 -e HOME=/tmp)
"${run[@]}" "$image" python -m pip check
"${run[@]}" "$image" python -c 'import importlib.util as u; assert u.find_spec("peppy") is None'
printf 'sample,value\nsynthetic,7\n' | "${run[@]}" -i "$image" \
  csvsql --query 'SELECT SUM(value) AS total FROM stdin'
"${run[@]}" -v "$workflows/misc/multiqc:/adapter:ro" "$image" \
  python -m unittest discover -s /adapter/.tests -p test_create_mqc_config.py
"${run[@]}" "$image" conda list --export > packages.txt
git diff -- packages.txt
```

Review the export for unexpected dependencies, including any return of peppy.
Check Conda startup for plugin errors. Exercise the host reader and sheet rule
with synthetic data, pass the result through the adapter in this image and
verify the rendered report headers, text IDs, annotations and numeric formatting.
Publish the tested tag, record its registry digest in the release PR and link
the workflow PR selecting that tag in `docker.config`. Run the workflow dry runs
and check the selection on the integration fixture before production promotion.
