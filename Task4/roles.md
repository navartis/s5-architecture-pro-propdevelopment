# Ролевая модель RBAC для PropDevelopment

| Роль | Права роли | Группы пользователей |
| --- | --- | --- |
| `cluster-admin` (встроенная) | Полный доступ к кластеру: управление ресурсами, RBAC, пространствами имен и настройками. Используется как осознанное исключение для небольшой группы платформенных администраторов. | `platform-admins` (DevOps-инженеры) |
| `security-auditor` (ClusterRole) | `get`, `list`, `watch`: `secrets`, `pods`, `events`, `serviceaccounts`, `roles`, `rolebindings`, `clusterroles`, `clusterrolebindings`. Без `create`, `update`, `delete`. | `security` (специалист по ИБ) |
| `cluster-viewer` (ClusterRole) | `get`, `list`, `watch`: `pods`, `services`, `configmaps`, `events`, `namespaces`, `nodes`, `persistentvolumeclaims`, `pods/log`, `deployments`, `statefulsets`, `daemonsets`, `replicasets`. Без `secrets`. | `operations` (инженеры эксплуатации и дежурные) |
| `developer` (Role в `development`) | `get`, `list`, `watch`, `create`, `update`, `patch`, `delete`: `deployments`, `statefulsets`, `replicasets`, `pods`, `services`, `configmaps`, `persistentvolumeclaims`; `pods/log` и `events` только чтение. Без `secrets`. | `developers` (разработчики продуктовых команд) |

Группы задаются в поле O сертификата X.509. Пользователи: `alice` (`developers`), `bob` (`platform-admins`), `carol` (`security`), `dave` (`operations`).

Бизнес-аналитики, менеджеры и операционная команда менеджеров доступа к кластеру не получают: их рабочий контур - DWH и BI. Роль `developer` действует только в namespace `development`, production-пространства контролирует `platform-admins`.

Namespace `development` имеет метки PodSecurity `restricted`, поэтому право `create pods` не позволяет разработчику создать привилегированный или hostPath-под. Файл `Task4/users.kubeconfig` содержит только контексты `alice`, `bob`, `carol`, `dave`; административный контекст в него не копируется.
