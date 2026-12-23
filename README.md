# Проектная работа 5 спринта: PropDevelopment

## Minikube в репозитории

- Проект использует `.minikube` и `.kube/config`
- Скрипты Task4, Task6, Task7 и обертки [./scripts/minikube](scripts/minikube), [./scripts/kubectl](scripts/kubectl) выставляют окружение сами
- Docker-контейнер и Docker storage остаются глобальными
- Все команды запуска и удаления должны содержать `-p sprint5`
- ⚠️ Не запускайте `minikube stop`, `minikube start` или `minikube delete` без `-p sprint5`: это затронет профиль `minikube`
- Проверить профиль проекта: `./scripts/minikube status -p sprint5`
- После запуска используйте контекст `sprint5`: `./scripts/kubectl config use-context sprint5` или `./scripts/kubectl --context=sprint5`
- Audit policy профиля лежит в `.minikube/files/etc/ssl/certs/audit-policy.yaml`.

Удалить только рабочий профиль проекта:

```bash
./scripts/minikube delete -p sprint5
```

## Окружение

- Docker Desktop
- Minikube 1.39.0 с драйвером Docker
- `kubectl`
- Python 3
- `openssl` для Task4

Проверка окружения:

```bash
docker version
./scripts/minikube version
./scripts/kubectl version --client
python3 --version
```

## Запуск отдельного профиля

Артефакты Minikube и kubeconfig проекта лежат в `.minikube/` и `.kube/config`. Скрипты Task4, Task6, Task7 и обертки [scripts/minikube](scripts/minikube), [scripts/kubectl](scripts/kubectl) выставляют окружение сами. Source не нужен.

```bash
./scripts/minikube start -p sprint5 --driver=docker --memory=6144 --cpus=4 --cni=calico
./scripts/kubectl config use-context sprint5
./scripts/kubectl get nodes
```

Профиль создается с Calico: без CNI, который реализует NetworkPolicy, политики Task5 не влияют на трафик. Если профиль уже создан, достаточно `scripts/minikube start -p sprint5`.

Все команды ниже выполняются из корня репозитория. Для ручных команд Minikube и kubectl используйте [scripts/minikube](scripts/minikube) и [scripts/kubectl](scripts/kubectl). Скрипты Task4, Task6, Task7 выставляют окружение сами.

## Task1: безопасность данных

Секретные данные - это ключи и секреты, учетные данные и CVV-код. Паспортные данные, биометрия, платежные карты и банковские реквизиты отнесены к конфиденциальным данным. Риски показаны на уровне классов данных, а не отдельно для каждого типа чтобы не дублировать пять рисков для каждого типа.

## Task2: проверочный лист

Файл [Task2/business-systems-checklist.md](Task2/business-systems-checklist.md) содержит вопросы по пяти разделам шаблона и дополнительный раздел VI для специфики PropDevelopment.

## Task3: интеграция умного дома

Требования к интеграции описаны в [Task3/integration-requirements.md](Task3/integration-requirements.md). Исходящие вызовы к партнеру идут через egress gateway в контуре умного дома; на диаграмме контейнеров также показаны SIEM и KMS/Vault.

## Task4: RBAC

```bash
./Task4/01-create-users.sh
./Task4/02-create-roles.sh
./Task4/03-bind-users.sh
```

Проверка прав:

```bash
KUBECONFIG="$PWD/Task4/users.kubeconfig" scripts/kubectl --context=alice auth can-i create deployments -n development
KUBECONFIG="$PWD/Task4/users.kubeconfig" scripts/kubectl --context=alice auth can-i get secrets -n development
KUBECONFIG="$PWD/Task4/users.kubeconfig" scripts/kubectl --context=alice auth can-i create deployments -n default
KUBECONFIG="$PWD/Task4/users.kubeconfig" scripts/kubectl --context=bob auth can-i create namespaces
KUBECONFIG="$PWD/Task4/users.kubeconfig" scripts/kubectl --context=carol auth can-i get secrets -A
KUBECONFIG="$PWD/Task4/users.kubeconfig" scripts/kubectl --context=dave auth can-i list pods -A
KUBECONFIG="$PWD/Task4/users.kubeconfig" scripts/kubectl --context=dave auth can-i create deployments -n development
```

Ожидается:

| Проверка | Результат |
| --- | --- |
| `alice` создает Deployment в `development` | `yes` |
| `alice` читает секреты в `development` | `no` |
| `alice` создает Deployment в `default` | `no` |
| `bob` создает namespace | `yes` |
| `carol` читает секреты во всех namespace | `yes` |
| `dave` смотрит pod во всех namespace | `yes` |
| `dave` создает Deployment в `development` | `no` |

Ролевая модель описана в [Task4/roles.md](Task4/roles.md). 

Сертификаты и `users.kubeconfig` создаются скриптами локально и не коммитятся. 

В `users.kubeconfig` только контексты `alice`, `bob`, `carol`, `dave`, без административного. 

Скрипт [01-create-users.sh](Task4/01-create-users.sh) обновляет адрес apiserver и CA и перевыпускает сертификаты, поэтому его можно повторно запускать после перезапуска или пересоздания Minikube. 

Namespace `development` имеет метки PodSecurity `restricted`, поэтому право `create pods` не позволяет создать привилегированный или hostPath pod.

## Task5: сетевые политики

```bash
./scripts/kubectl apply -f Task5/services.yaml
./scripts/kubectl apply -f Task5/non-admin-api-allow.yaml
./scripts/kubectl -n network-demo rollout status deploy/front-end-app
```

Проверка разрешенного и запрещенного трафика:

```bash
./scripts/kubectl -n network-demo exec deploy/front-end-app -- wget -qO- --timeout=2 http://back-end-api
./scripts/kubectl -n network-demo exec deploy/admin-front-end-app -- wget -qO- --timeout=2 http://admin-back-end-api
./scripts/kubectl -n network-demo exec deploy/front-end-app -- wget -qO- --timeout=2 http://admin-back-end-api
./scripts/kubectl -n network-demo exec deploy/admin-front-end-app -- wget -qO- --timeout=2 http://back-end-api
./scripts/kubectl -n network-demo run test-$RANDOM --rm -i --restart=Never --image=alpine -- sh -c 'wget -qO- --timeout=2 http://front-end'
```

Первые две команды возвращают HTML NGINX, остальные завершаются ошибкой или тайм-аутом. Подробные проверки и ожидаемые результаты - в [Task5/README.md](Task5/README.md).

## Task6: аудит активности

Аудит в Minikube пишет события в stdout apiserver: файл `/var/log/audit.log` внутри control plane на хост не отдается. Audit policy копируется в штатный каталог Minikube, после чего профиль `sprint5` перезапускается с флагами аудита:

```bash
mkdir -p .minikube/files/etc/ssl/certs
cp Task6/audit-policy.yaml .minikube/files/etc/ssl/certs/audit-policy.yaml
./scripts/minikube stop -p sprint5
./scripts/minikube start -p sprint5 --driver=docker --memory=6144 --cpus=4 --cni=calico \
  --extra-config=apiserver.audit-policy-file=/etc/ssl/certs/audit-policy.yaml \
  --extra-config=apiserver.audit-log-path=-
```

После перезапуска apiserver необходимо повторно выполнить [Task4/01-create-users.sh](Task4/01-create-users.sh), чтобы обновить адрес и сертификаты в `Task4/users.kubeconfig`.

После запуска:

```bash
./scripts/kubectl -n kube-system create secret generic default-token-local --from-literal=token=dummy
./Task6/simulate-incident.sh
./scripts/kubectl config set-context --current --namespace=default
APISERVER_POD=$(scripts/kubectl -n kube-system get pods -l component=kube-apiserver -o jsonpath='{.items[0].metadata.name}')
./scripts/kubectl -n kube-system logs "$APISERVER_POD" > Task6/audit.log
python3 Task6/filter-audit.py Task6/audit.log > Task6/audit-extract.json
python3 -m json.tool Task6/audit-extract.json > /dev/null
```

`default-token-local` - тестовая фикстура. Kubernetes 1.37 больше не создает служебный `default-token`. После сбора доказательств ресурсы удаляются:

```bash
./scripts/kubectl delete namespace secure-ops
./scripts/kubectl -n kube-system delete secret default-token-local --ignore-not-found
./scripts/kubectl config set-context --current --namespace=default
```

Результаты и ограничения анализа описаны в [Task6/analysis.md](Task6/analysis.md) и [Task6/README.md](Task6/README.md). Полный `Task6/audit.log` в репозиторий не коммитится.

## Task7: PodSecurity и OPA Gatekeeper

```bash
./Task7/gatekeeper/install-gatekeeper.sh
./scripts/kubectl apply -f Task7/01-create-namespace.yaml
./scripts/kubectl apply -f Task7/gatekeeper/constraint-templates
./scripts/kubectl wait --for=condition=Established \
  crd/privilegedcontainer.constraints.gatekeeper.sh \
  crd/hostpath.constraints.gatekeeper.sh \
  crd/runasnonroot.constraints.gatekeeper.sh \
  crd/readonlyrootfilesystem.constraints.gatekeeper.sh \
  --timeout=120s
./scripts/kubectl apply -f Task7/gatekeeper/constraints
./Task7/verify/verify-admission.sh
./Task7/verify/validate-security.sh
```

Ожидается: небезопасные манифесты отклоняет PodSecurity `restricted`, [gatekeeper-only-probe.yaml](Task7/verify/gatekeeper-only-probe.yaml) проходит PodSecurity и отклоняется Gatekeeper, безопасные манифесты проходят admission. Версия Gatekeeper закреплена в установочном скрипте как 3.24.0. Подробности и фактические выводы - в [Task7/README_FOR_REVIEWER.md](Task7/README_FOR_REVIEWER.md).
