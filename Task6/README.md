# Аудит активности

## Включение аудита в Minikube

Audit policy лежит в [Task6/audit-policy.yaml](audit-policy.yaml). Для запуска профиля `sprint5` из корня репозитория:

```bash
mkdir -p .minikube/files/etc/ssl/certs
cp Task6/audit-policy.yaml .minikube/files/etc/ssl/certs/audit-policy.yaml
scripts/minikube stop -p sprint5
scripts/minikube start -p sprint5 --driver=docker --memory=6144 --cpus=4 --cni=calico \
  --extra-config=apiserver.audit-policy-file=/etc/ssl/certs/audit-policy.yaml \
  --extra-config=apiserver.audit-log-path=-
```

В этом режиме audit-события пишутся в stdout apiserver. Файл `/var/log/audit.log` внутри control plane на хост не отдается, поэтому лог собирается через `kubectl logs`:

```bash
APISERVER_POD=$(scripts/kubectl -n kube-system get pods -l component=kube-apiserver -o jsonpath='{.items[0].metadata.name}')
scripts/kubectl -n kube-system logs "$APISERVER_POD" > Task6/audit.log
```

`Task6/audit.log` - локальный сгенерированный файл, в репозиторий не коммитится.

## Подготовка секрета

В Kubernetes 1.37 служебный `default-token` не создается автоматически. Чтобы шаг скрипта с обращением к секрету был реальным, перед прогоном создан тестовый секрет:

```bash
scripts/kubectl -n kube-system create secret generic default-token-local --from-literal=token=dummy
```

Это не настоящий токен. После анализа секрет удаляется.

## Симуляция

Скрипт из задания лежит в [Task6/simulate-incident.sh](simulate-incident.sh). Он меняет текущий namespace в `KUBECONFIG` проекта (`.kube/config`), поэтому запускать его нужно из обычной оболочки с правом записи в этот файл.

```bash
./Task6/simulate-incident.sh
scripts/kubectl config set-context --current --namespace=default
```

## Фильтрация

```bash
python3 Task6/filter-audit.py Task6/audit.log > Task6/audit-extract.json
python3 -m json.tool Task6/audit-extract.json > /dev/null
```

Скрипт выбирает последнюю доступную стадию для каждого `auditID` (`ResponseComplete`, `ResponseStarted`, `RequestReceived`) и ищет:

- `get`/`list`/`watch` секретов от `system:serviceaccount:secure-ops:monitoring`;
- создание пода с `privileged: true`;
- `subresource: exec` (Kubernetes пишет exec как `verb: get`);
- создание RoleBinding в `secure-ops`;
- упоминание `audit-policy` в полях запроса.

## Результат

В [Task6/audit-extract.json](audit-extract.json) попали четыре события: попытка чтения секрета (403), создание привилегированного пода (201), exec в coredns (101, команда не выполнилась из-за отсутствия `cat`) и создание RoleBinding `escalate-binding` (201). События удаления audit-policy нет: команда `kubectl delete -f /etc/kubernetes/audit-policy.yaml` не нашла файл и не дошла до API.

Audit policy из задания логирует RBAC-объекты только на уровне `Metadata`, потому что правило `RequestResponse` задано с `group: ""`. Поэтому `roleRef: cluster-admin` в событии RoleBinding отсутствует; это подтверждено чтением живого объекта до очистки. Подробности - в [Task6/analysis.md](analysis.md).

## Очистка

```bash
scripts/kubectl delete namespace secure-ops
scripts/kubectl -n kube-system delete secret default-token-local --ignore-not-found
scripts/kubectl config set-context --current --namespace=default
```
