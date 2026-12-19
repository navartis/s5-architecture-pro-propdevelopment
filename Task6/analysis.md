# Отчет по результатам анализа Kubernetes Audit Log

## Методика

- Кластер: Minikube 1.39.0, Kubernetes v1.37.0, профиль `sprint5`, CNI Calico.
- Audit policy: [Task6/audit-policy.yaml](audit-policy.yaml), уровень `RequestResponse` для pods, secrets, configmaps, serviceaccounts, roles и rolebindings и `Metadata` для всех ресурсов.
- Аудит включен с `apiserver.audit-log-path=-`; лог собран из stdout apiserver, потому что `/var/log/audit.log` внутри control plane на хост не отдается.
- Окно анализа: 2026-12-19T17:19:13Z - 2026-12-19T17:19:14Z. Скрипт симуляции запускался от `minikube-user`.
- В Kubernetes 1.37 больше не создается служебный `default-token`. Для шага с обращением к секрету в `kube-system` был создан тестовый секрет `default-token-local`; это фикстура, а не реальный токен.

## Подозрительные события

### 1. Доступ к секретам

- Кто: `minikube-user`, impersonatedUser `system:serviceaccount:secure-ops:monitoring`.
- Где: `kube-system`, секрет `default-token-local`.
- Событие: `get`, код ответа 403, auditID `821a6920-537d-4ee7-9356-a3d43c7ef430`.
- Почему подозрительно: сервисный аккаунт из другого namespace пытается читать секрет в `kube-system`. Запрос отклонен, данных секрета не получено. Проверка `kubectl auth can-i get secrets` для этого SA перед эскалацией выдала `no`.
- Важно: инициатор - `minikube-user`; он использовал impersonation, чтобы действовать от имени SA.

### 2. Привилегированные поды

- Кто: `minikube-user`.
- Где: `secure-ops`, под `privileged-pod`.
- Событие: `create`, код ответа 201, auditID `7685e0ba-5aa1-436c-b73d-b52a32881928`.
- Комментарий: в `requestObject` контейнер имеет `securityContext.privileged: true`. Такой под получает доступ к хосту и обходит изоляцию контейнера.

### 3. Использование kubectl exec в чужом поде

- Кто: `minikube-user`.
- Где: `kube-system`, под `coredns-559f6c778d-z2hgq`.
- Событие: `verb: get`, `subresource: exec`, код 101, auditID `52531fc4-676a-4e63-acf2-f5b4b5f4a177`.
- Что делал: пытался выполнить `cat /etc/resolv.conf` в контейнере coredns. Контейнер distroless, команда `cat` не найдена, exec завершился ошибкой, но сам запрос попал в аудит.
- Важно: Kubernetes пишет exec как `verb: get` с `subresource: exec`, а не как `create`. Проверка из задания с `jq` по `verb=="create"` такое событие пропустит.

### 4. Создание RoleBinding с правами cluster-admin

- Кто: `minikube-user`.
- Где: `secure-ops`, RoleBinding `escalate-binding`.
- Событие: `create`, код ответа 201, auditID `bcd6babb-9fa5-4971-9345-7442bdd05888`.
- К чему привело: привязка дает ServiceAccount `monitoring` права ClusterRole `cluster-admin` в namespace `secure-ops`. После создания `kubectl auth can-i get secrets -n secure-ops --as=system:serviceaccount:secure-ops:monitoring` возвращает `yes`. Это эскалация прав в пределах namespace, а не на весь кластер: `kubectl auth can-i get secrets -A` для того же SA возвращает `no`. Эти проверки выполнены отдельно после сбора audit.log и в [audit-extract.json](audit-extract.json) не входят.
- Ограничение аудита: в переданной audit policy правило `RequestResponse` задано с `group: ""`, поэтому объекты RBAC (`roles`, `rolebindings`) логируются только на уровне `Metadata`. Поле `requestObject` с `roleRef` в событии отсутствует. Фактический `roleRef: ClusterRole/cluster-admin` подтвержден чтением живого RoleBinding до очистки. В [audit-extract.json](audit-extract.json) событие имеет категорию `rolebinding-create`.

### 5. Удаление audit-policy.yaml

- Команда из скрипта: `kubectl delete -f /etc/kubernetes/audit-policy.yaml --as=admin`.
- Результат: файл по этому пути на машине, где запускался скрипт, отсутствует. Команда завершилась ошибкой до обращения к API, поэтому события в audit.log нет.
- Вывод: удаление audit policy не произошло, аудит продолжал работать. Возможные последствия при реальном удалении - потеря журналирования; в этом прогоне они не наступили.

## Вывод

Симуляция выполнялась от имени `minikube-user` - администратора Minikube. Это не внешний злоумышленник, а демонстрация действий, доступных при скомпрометированных admin-правах или ошибке в CI/CD.

Наиболее опасное событие - создание `escalate-binding`: оно превращает обычный ServiceAccount в администратора namespace `secure-ops`. Если такой RoleBinding появится в рабочем кластере, а токен SA будет похищен, атакующий получит доступ к секретам и ресурсам namespace. Доступ к секрету в `kube-system` был отклонен, привилегированный под создан, exec в системный под предпринят, но не выполнен из-за отсутствия `cat`.

## Ошибки RBAC и рекомендации

- Возможность создавать RoleBinding на `cluster-admin` дает namespace-администратору путь к полной эскалации прав. Нужно ограничить `create`/`bind` для RoleBinding и ClusterRoleBinding, запретить привязку к `cluster-admin` через admission-политику и оставить такие операции только для платформенной команды.
- Для сервисных аккаунтов нужен минимальный набор прав. `monitoring` не должен получать `cluster-admin` даже в одном namespace без отдельного согласования.
- Нужно алертить на создание привилегированных подов, exec в системные поды, чтение секретов из другого namespace и создание привязок к высокопривилегированным ролям.
- Audit policy стоит расширить: добавить `group: "rbac.authorization.k8s.io"` в правило `RequestResponse`, чтобы в журнале был `requestObject` с `roleRef`. Сейчас администратор видит только факт создания RoleBinding, но не его содержание.
- Для проверки exec в аудите нужно использовать `subresource=="exec"` без ограничения по `verb`. Исполнитель в Kubernetes пишет `get`.
- Учетные записи с `cluster-admin` должны быть ограничены и защищены MFA. Действия администраторов должны проходить ревью.

## Ограничения прогона

- `kubectl exec` в coredns не выполнился из-за отсутствия `cat` в Distroless-образе.
- `kubectl delete -f /etc/kubernetes/audit-policy.yaml` не дошел до API.
- Роль `cluster-admin` в RoleBinding действует только в namespace. Это не ClusterRoleBinding.
- Проверка `kubectl auth can-i` в скрипте вернула `no` для секретов до эскалации.
