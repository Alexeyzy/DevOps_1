#!/usr/bin/env bash
# Verify private services using temporary local port-forwards. No public ingress.
set -euo pipefail
cluster=$(terraform output -raw cluster_name)
context=$(kubectl config current-context)
[[ "$context" == */"$cluster" || "$context" == "$cluster" ]] || { echo 'Wrong Kubernetes context'; exit 1; }
pids=()
tmp=$(mktemp -d)
cleanup() { for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done; rm -rf "$tmp"; }
trap cleanup EXIT
forward() { kubectl -n "$1" port-forward --address 127.0.0.1 "svc/$2" "$3" >"$tmp/$2.log" 2>&1 & pids+=("$!"); }
forward final-project django-app 18080:80
forward jenkins jenkins 18081:8080
forward argocd argocd-server 18443:443
forward monitoring monitoring-grafana 13000:80
forward monitoring monitoring-prometheus 19090:9090
request() { curl --fail --silent --show-error --retry 15 --retry-connrefused --retry-delay 1 --max-time 15 "$@"; }
echo '=== Django database health ==='; request http://127.0.0.1:18080/health/; echo
echo '=== Jenkins ==='; request -o /dev/null -w 'Jenkins HTTP %{http_code}\n' http://127.0.0.1:18081/login
echo '=== Argo CD ==='; request -k https://127.0.0.1:18443/healthz; echo
echo '=== Grafana ==='; request http://127.0.0.1:13000/api/health; echo
echo '=== Grafana provisioned dashboards / data sources ==='
python3 - <<'GRAFANA_PY'
import base64, json, subprocess, urllib.request
raw = subprocess.check_output(['kubectl','-n','monitoring','get','secret','monitoring-grafana','-o','json'])
secret = json.loads(raw)['data']
user, password = (base64.b64decode(secret[k]).decode() for k in ('admin-user','admin-password'))
auth = base64.b64encode(f'{user}:{password}'.encode()).decode()
for path in ('/api/datasources', '/api/search?type=dash-db'):
    req = urllib.request.Request('http://127.0.0.1:13000'+path, headers={'Authorization':'Basic '+auth})
    with urllib.request.urlopen(req, timeout=15) as resp:
        result = json.load(resp)
    print(path, 'count:', len(result))
    print(json.dumps([{k:v for k,v in item.items() if k in ('name','type','title')} for item in result[:12]], ensure_ascii=False))
GRAFANA_PY
echo '=== Prometheus ==='; request http://127.0.0.1:19090/-/ready; echo
for q in 'count(up == 1)' 'count(up{namespace="final-project",service="django-app"} == 1)' 'sum(rate(container_cpu_usage_seconds_total{namespace="final-project",container="django"}[2m]))' 'sum(container_memory_working_set_bytes{namespace="final-project",container="django"})'; do
  echo "PromQL: $q"
  request --get --data-urlencode "query=$q" http://127.0.0.1:19090/api/v1/query | jq '{status, result: .data.result}'
done
