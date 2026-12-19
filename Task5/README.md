# Сетевые политики

Проверка NetworkPolicy требует CNI, который их реализует. В Minikube по умолчанию такой CNI не подходит, поэтому кластер создается с `--cni=calico`. Без Calico объект NetworkPolicy применится, но трафик не изменится.

## Запуск

```bash
scripts/kubectl apply -f Task5/services.yaml
scripts/kubectl apply -f Task5/non-admin-api-allow.yaml
for d in front-end-app back-end-api-app admin-front-end-app admin-back-end-api-app; do
  scripts/kubectl -n network-demo rollout status deploy/$d
done
```

## Проверка

Разрешенные направления в обе стороны:

```bash
scripts/kubectl -n network-demo exec deploy/front-end-app -- wget -qO- --timeout=2 http://back-end-api
scripts/kubectl -n network-demo exec deploy/back-end-api-app -- wget -qO- --timeout=2 http://front-end
scripts/kubectl -n network-demo exec deploy/admin-front-end-app -- wget -qO- --timeout=2 http://admin-back-end-api
scripts/kubectl -n network-demo exec deploy/admin-back-end-api-app -- wget -qO- --timeout=2 http://admin-front-end
```

Запрещенные направления, посторонний pod и pod из другого namespace:

```bash
scripts/kubectl -n network-demo exec deploy/front-end-app -- wget -qO- --timeout=2 http://admin-back-end-api
scripts/kubectl -n network-demo exec deploy/admin-front-end-app -- wget -qO- --timeout=2 http://back-end-api
scripts/kubectl -n network-demo run test-$RANDOM --rm -i --restart=Never --image=alpine -- sh -c 'wget -qO- --timeout=2 http://front-end'
scripts/kubectl run test-$RANDOM --rm -i --restart=Never --image=alpine -- sh -c 'wget -qO- --timeout=2 http://front-end.network-demo'
```

Ожидается: разрешенные запросы возвращают HTML NGINX, запрещенные завершаются ошибкой или тайм-аутом, посторонний pod не достучится ни к одному сервису, pod из другого namespace не достучится до сервисов в `network-demo`.

Политики лежат в [Task5/non-admin-api-allow.yaml](non-admin-api-allow.yaml). В нем шесть объектов: default-deny, разрешение DNS и четыре направленных разрешения для пар.
