# PodSecurity и OPA Gatekeeper

## Что установлено

- OPA Gatekeeper 3.24.0 в namespace `gatekeeper-system`. С Minikube Kubernetes v1.37.0 совместим.
- Namespace `audit-zone` с метками `pod-security.kubernetes.io/enforce=restricted`, `audit=restricted`, `warn=restricted`.
- Четыре ConstraintTemplate: `privilegedcontainer`, `hostpath`, `runasnonroot`, `readonlyrootfilesystem`.
- Четыре constraint: `privileged-container`, `hostpath`, `runasnonroot`, `readonlyrootfs` в `audit-zone`.

Файл [Task7/gatekeeper/constraint-templates/readonlyrootfs.yaml](gatekeeper/constraint-templates/readonlyrootfs.yaml) создает ConstraintTemplate с именем `readonlyrootfilesystem`: Gatekeeper требует, чтобы имя шаблона совпадало с lowercase от CRD Kind `ReadOnlyRootFilesystem`. Имя файла и имя constraint оставлены как `readonlyrootfs`.

## Применение шаблонов и ограничений

```bash
scripts/kubectl apply -f Task7/gatekeeper/constraint-templates
scripts/kubectl wait --for=condition=Established \
  crd/privilegedcontainer.constraints.gatekeeper.sh \
  crd/hostpath.constraints.gatekeeper.sh \
  crd/runasnonroot.constraints.gatekeeper.sh \
  crd/readonlyrootfilesystem.constraints.gatekeeper.sh \
  --timeout=120s
scripts/kubectl apply -f Task7/gatekeeper/constraints
```

Шаблоны создают CRD асинхронно. Перед применением constraint нужно дождаться состояния Established.

## Проверка

```bash
./Task7/verify/verify-admission.sh
./Task7/verify/validate-security.sh
```

[verify-admission.sh](verify/verify-admission.sh) проверяет по очереди каждый файл:

- три небезопасных манифеста отклоняются PodSecurity `restricted`
- [verify/gatekeeper-only-probe.yaml](verify/gatekeeper-only-probe.yaml) проходит PodSecurity и отклоняется Gatekeeper
- три безопасных манифеста проходят admission

[validate-security.sh](verify/validate-security.sh) проверяет метки namespace, поды Gatekeeper, наличие шаблонов и constraint.

## Фактический результат

```
OK: PodSecurity rejected Task7/insecure-manifests/01-privileged-pod.yaml
OK: PodSecurity rejected Task7/insecure-manifests/02-hostpath-pod.yaml
OK: PodSecurity rejected Task7/insecure-manifests/03-root-user-pod.yaml
OK: Gatekeeper rejected gatekeeper-only-probe
OK: Task7/secure-manifests/01-secure.yaml accepted by admission
OK: Task7/secure-manifests/02-secure.yaml accepted by admission
OK: Task7/secure-manifests/03-secure.yaml accepted by admission
```

[validate-security.sh](verify/validate-security.sh) завершился с кодом 0: метки namespace, оба deployment Gatekeeper, четыре ConstraintTemplate и четыре constraint найдены.

## Как это доказывает оба слоя

В `audit-zone` PodSecurity `restricted` стоит раньше webhook-а Gatekeeper, поэтому небезопасные манифесты отклоняет PodSecurity, и до Gatekeeper запрос не доходит. Для проверки самого Gatekeeper добавлен [verify/gatekeeper-only-probe.yaml](verify/gatekeeper-only-probe.yaml): под соответствует `restricted` (runAsNonRoot, seccomp, capabilities), но не задает `readOnlyRootFilesystem`. Его пропускает PodSecurity и отклоняет Gatekeeper с сообщением:

```
admission webhook "validation.gatekeeper.sh" denied the request: [readonlyrootfs] Container app must set readOnlyRootFilesystem: true
```

## Особенности

- В установке Gatekeeper ресурсы constraint называются в единственном числе: `hostpath`, `privilegedcontainer`, `runasnonroot`, `readonlyrootfilesystem`. Команда `kubectl get constraints` в этой установке не поддерживается - используйте эти имена или [Task7/verify/validate-security.sh](verify/validate-security.sh).
- `runasnonroot` требует явного `runAsNonRoot: true` в каждом container, initContainer и ephemeralContainer. `privileged` проверяет те же три вида контейнеров.
- [Task7/audit-policy.yaml](audit-policy.yaml) - копия политики из Task6 для единообразия.
- После установки `gatekeeper-audit` один раз перезапустился. [validate-security.sh](verify/validate-security.sh) ждет Ready у подов и не падает из-за кратковременного рестарта.
