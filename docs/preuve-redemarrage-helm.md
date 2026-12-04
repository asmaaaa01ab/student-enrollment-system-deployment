# Preuve de redémarrage sur le déploiement Helm (issue #13)

## Objectif
Refaire la preuve de redémarrage de l'issue #9, mais cette fois sur l'application déployée avec le **chart Helm** (issue #11) sur Minikube. Je montre que Kubernetes répare tout seul l'application quand un pod est supprimé, quand un processus plante ou quand une sonde de santé échoue, et que les données de MySQL survivent à la suppression de son pod.

## Environnement
- Cluster : Minikube, namespace `student-enrollment`.
- Déploiement : release Helm `student-enrollment` (6 services, MySQL, ConfigMap, Secret, Ingress), installée avec `values-minikube.yaml`.
- Accès à l'application : `minikube tunnel`, puis `http://127.0.0.1/home` dans le navigateur (pas besoin de `kubectl port-forward` comme dans l'issue #9, car l'Ingress est exposé par le tunnel).
- Dans chaque scénario, un 2e volet de terminal suit les pods en direct avec `kubectl get pods -n student-enrollment -w`.

**État de départ.** Tous les pods sont en `1/1 Running`, et les secrets `sh.helm.release.v1.student-enrollment.v1` et `.v2` prouvent que le déploiement est géré par Helm.

![état initial](captures-helm/00-etat-initial.png)

## Scénario 1 : suppression d'un pod `course-service`

**Commandes**
```powershell
$pod = kubectl get pods -n student-enrollment -l app=course-service -o jsonpath="{.items[0].metadata.name}"
kubectl delete pod $pod -n student-enrollment
```

**Captures**

Avant : les deux pods de `course-service` tournent (`1/1 Running`).

![avant](captures-helm/s1-avant.png)

Pendant : l'ancien pod passe en `Terminating`, un nouveau apparaît en `Pending`, `ContainerCreating` puis `Running`.

![pendant](captures-helm/s1-pendant.png)

Après : deux pods de `course-service` sont de nouveau `1/1 Running`, dont un tout neuf.

![après](captures-helm/s1-apres.png)

**Explication**
Le chart demande 2 réplicas pour `course-service`. Le Deployment compare en permanence ce nombre au nombre de pods existants : après la suppression, il en manquait un, donc il en a créé un nouveau avec un autre nom. Pendant ce temps, le second pod a continué de répondre, donc l'application est restée accessible.

## Scénario 2 : plantage du processus (`kill 1`)

**Commandes**
```powershell
kubectl get pods -n student-enrollment -l app=course-service
$pod = kubectl get pods -n student-enrollment -l app=course-service -o jsonpath="{.items[0].metadata.name}"
kubectl exec $pod -n student-enrollment -- kill 1
```

**Captures**

Avant : `RESTARTS` vaut 0.

![avant](captures-helm/s2-avant.png)

Après : le pod est passé brièvement en `Error` puis `0/1`, et revient en `1/1 Running` avec `RESTARTS` à 1. Son nom n'a pas changé.

![après](captures-helm/s2-apres.png)

**Explication**
Le processus numéro 1 du conteneur est l'application Java elle-même. En le tuant, j'ai arrêté le conteneur : Kubernetes l'a relancé **dans le même pod** (le nom est identique) et a incrémenté le compteur `RESTARTS`. Le pod est resté `0/1` le temps que l'application redémarre, puis la sonde readiness est redevenue verte. Pendant ce temps, l'autre réplica a continué de servir les requêtes.

## Scénario 3 : sonde liveness en échec

Avec Helm, les Deployments sont générés par le chart. Au lieu de modifier un fichier, j'ai changé la sonde directement sur le cluster avec `kubectl patch`. Le JSON est écrit dans un fichier, car PowerShell déforme les guillemets passés en ligne de commande.

**Commandes**
```powershell
'[{"op":"replace","path":"/spec/template/spec/containers/0/livenessProbe/httpGet/path","value":"/inexistant"}]' | Set-Content -Encoding ascii $env:TEMP\bad.json
kubectl patch deployment student-service -n student-enrollment --type=json --patch-file $env:TEMP\bad.json
kubectl describe pod <pod-student-service> -n student-enrollment
kubectl get pods -n student-enrollment -l app=student-service
```
Puis, pour remettre la bonne sonde :
```powershell
'[{"op":"replace","path":"/spec/template/spec/containers/0/livenessProbe/httpGet/path","value":"/actuator/health/liveness"}]' | Set-Content -Encoding ascii $env:TEMP\good.json
kubectl patch deployment student-service -n student-enrollment --type=json --patch-file $env:TEMP\good.json
```

**Captures**

Avant : `student-service` est stable, en `1/1 Running`.

![avant](captures-helm/s3-avant.png)

Les événements du pod (section Events) : la sonde liveness échoue.

![describe](captures-helm/s3-describe.png)

Le compteur `RESTARTS` augmente.

![restarts](captures-helm/s3-restarts.png)

Après avoir remis le bon chemin : le service est de nouveau stable.

![retour](captures-helm/s3-retour.png)

**Explication**
Le chemin `/inexistant` renvoie une erreur 404, donc la sonde liveness échoue. Avec `periodSeconds: 10` et `failureThreshold: 3`, après environ 30 secondes d'échecs de suite, Kubernetes considère le conteneur comme défaillant : il affiche `Liveness probe failed`, le tue et le redémarre, ce qui fait monter `RESTARTS`. Tant que le mauvais chemin reste en place, le cycle recommence. Après le second `kubectl patch` avec `/actuator/health/liveness`, un nouveau pod est créé et reste stable.

Ce `patch` est un changement **direct sur le cluster**, qui ne passe pas par le chart : un `helm upgrade` aurait remis la valeur du chart. Rien n'a été modifié dans les fichiers du dépôt.

## Scénario 4 : les données MySQL sont conservées

**Commandes**
```powershell
kubectl delete pod mysql-0 -n student-enrollment
kubectl get pods -n student-enrollment -l app=mysql -w
kubectl get pvc -n student-enrollment
```

**Captures**

Avant : je m'inscris à un cours dans l'application, et l'inscription apparaît dans *My Enrollments*.

![avant](captures-helm/s4-avant.png)

Après : une fois `mysql-0` revenu en `1/1 Running` et les autres services stables, l'inscription est toujours là.

![après](captures-helm/s4-apres.png)

Le volume : le PVC `mysql-data` (2 Gi) est `Bound`.

![pvc](captures-helm/s4-pvc.png)

**Explication**
Les données de MySQL ne sont pas dans le pod mais dans le volume persistant `mysql-data`. `mysql-0` est géré par un StatefulSet : après sa suppression, il est recréé avec le **même nom** et le **même volume**. MySQL retrouve donc ses fichiers, et l'inscription créée avant la suppression existe toujours après. Les services qui utilisent MySQL peuvent redémarrer brièvement le temps que la base redevienne disponible.

## Ce que j'ai appris
- Un Deployment maintient le nombre de pods voulu : si un pod disparaît, il en recrée un. Avec 2 réplicas, l'application reste disponible pendant ce temps.
- Quand le processus d'un conteneur s'arrête, Kubernetes le redémarre **dans le même pod**, et `RESTARTS` en garde la trace. Quand un pod est supprimé, il est remplacé par un **nouveau pod** avec un autre nom.
- La sonde liveness décide si un conteneur doit être redémarré, et la sonde readiness décide s'il reçoit du trafic.
- Pour qu'une base de données garde ses données, elles doivent être sur un volume persistant, géré ici par un StatefulSet.
- Un changement fait directement avec `kubectl patch` sur un déploiement géré par Helm n'est pas dans le chart : il est temporaire et serait écrasé par le prochain `helm upgrade`.