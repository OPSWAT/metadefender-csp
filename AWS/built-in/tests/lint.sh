#!/usr/bin/env bash
# Static checks for the AWS Built-in package: cfn-lint on every template, cfn-guard with the rules
# in tests/rules.guard, python byte-compilation of the Lambda sources, and a check that the
# forwarder inlined in spoke/mdss-spoke.yaml matches spoke/lambda/forwarder.py.
#
# Requirements: cfn-lint (pip install cfn-lint), cfn-guard (brew install cloudformation-guard
# or https://github.com/aws-cloudformation/cloudformation-guard), python3.
set -uo pipefail
cd "$(dirname "$0")/.."

templates=(hub/mdss-hub.yaml hub/mdss-hub-iam.yaml spoke/mdss-spoke.yaml stackset/mdss-spoke-stackset.yaml stackset/self-managed-roles.yaml)
rc=0

echo "== cfn-lint"
cfn-lint -- "${templates[@]}" || rc=1

echo "== cfn-guard (tests/rules.guard)"
for t in "${templates[@]}"; do
  cfn-guard validate --rules tests/rules.guard --data "$t" --show-summary fail || rc=1
done

echo "== python"
if python3 -m py_compile spoke/lambda/registrar.py spoke/lambda/forwarder.py; then
  echo "lambda sources compile"
else
  echo "lambda sources do not compile"; rc=1
fi

echo "== inline forwarder matches spoke/lambda/forwarder.py"
python3 - <<'EOF' || rc=1
import re, sys
tpl = open("spoke/mdss-spoke.yaml").read()
m = re.search(r"ZipFile: \|\n((?:          .*\n|\n)+?)      Tags:", tpl)
inline = "\n".join(l[10:] if l.startswith("          ") else l for l in m.group(1).splitlines()).strip()
src = open("spoke/lambda/forwarder.py").read()
body = src.split('"""', 2)[2].strip()   # drop the module docstring of the reference copy
if inline != body:
    print("MISMATCH between inline forwarder and spoke/lambda/forwarder.py"); sys.exit(1)
print("identical")
EOF

exit $rc
