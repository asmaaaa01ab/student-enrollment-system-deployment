# Student Enrollment System : déploiement avec Docker, Kubernetes et Helm

[![CI - Docker](https://github.com/asmaaaa01ab/student-enrollment-system-deployment/actions/workflows/ci.yml/badge.svg)](https://github.com/asmaaaa01ab/student-enrollment-system-deployment/actions/workflows/ci.yml)
[![CD - Publier et déployer](https://github.com/asmaaaa01ab/student-enrollment-system-deployment/actions/workflows/cd.yml/badge.svg)](https://github.com/asmaaaa01ab/student-enrollment-system-deployment/actions/workflows/cd.yml)

Industrialisation d'une application **microservices Spring Boot** de gestion des inscriptions étudiantes : conteneurisation avec Docker, orchestration avec Kubernetes, packaging avec Helm et pipelines CI/CD avec GitHub Actions.


## Table des matières

- [Contexte général](#contexte-général)
- [Problématique](#problématique)
- [Stack technique](#stack-technique)
- [Architecture](#architecture)
- [Structure du projet](#structure-du-projet)
- [Pipelines CI/CD](#pipelines-cicd)
- [Utiliser le projet après un clone](#utiliser-le-projet-après-un-clone)
- [Preuve de redémarrage](#preuve-de-redémarrage)
- [État du projet et perspectives](#état-du-projet-et-perspectives)
- [Documentation détaillée](#documentation-détaillée)

---

## Contexte général

### L'application

**Student Enrollment System** permet à des étudiants de créer un compte, de se connecter, de consulter un catalogue de cours et de s'inscrire à ceux qu'ils choisissent. Elle repose sur une architecture de **7 microservices** Spring Boot, avec une passerelle d'API qui protège les routes par des jetons JWT.

### Le projet initial

Les services ont été développés dans un premier dépôt : **[student-enrollment-system-final](https://github.com/asmaaaa01ab/student-enrollment-system-final)**. Il contient le code applicatif (Spring Boot 3.2.0, Spring Cloud Gateway, Eureka, Spring Security et JWT, MySQL, Thymeleaf) et se lance sur le poste du développeur : Java 17, Maven et MySQL installés localement, puis sept applications démarrées une par une avec `./mvnw spring-boot:run`.

| Service | Port | Rôle |
|---|---|---|
| `eureka-server` | 8761 | Annuaire de services (découverte) |
| `api-gateway` | 8080 | Point d'entrée unique : routage et filtre JWT |
| `auth-service` | 8085 | Inscription, connexion, jetons JWT |
| `student-service` | 8081 | Gestion des étudiants |
| `course-service` | 8082 | Gestion des cours |
| `enrollment-service` | 8083 | Gestion des inscriptions |
| `frontend-service` | 8084 | Interface web (Thymeleaf et JavaScript) |

### Ce dépôt

Le présent dépôt, **[student-enrollment-system-deployment](https://github.com/asmaaaa01ab/student-enrollment-system-deployment)**, reprend ces services, les adapte pour fonctionner dans des conteneurs, puis les **déploie** de plusieurs façons : Docker Compose, Kubernetes (Minikube) et Helm, avec des pipelines d'intégration et de livraison continues. Une procédure pour Azure Kubernetes Service (AKS) est également préparée.

---

## Problématique

Le projet initial fonctionne bien en développement local, mais il pose plusieurs problèmes dès qu'on veut le **partager, le livrer ou le faire tourner ailleurs que sur un seul poste**.

| Limite | Constat dans le projet initial | Conséquence |
|---|---|---|
| Démarrage manuel et ordonné | Sept terminaux, avec un ordre à respecter : Eureka, la passerelle, les services métier, puis le frontend | Long, source d'erreurs, difficile à reproduire pour un nouvel arrivant |
| Dépendances installées sur le poste | Java 17, Maven 3.8+ et MySQL 8 doivent tourner sur `localhost:3306` | « Ça marche sur mon poste » : les versions et les réglages diffèrent d'une machine à l'autre |
| Adresses écrites en dur | `localhost` dans les URL de base de données, d'Eureka, dans le CORS de la passerelle (`allowedOrigins=http://localhost:8084`), dans `gateway.url` et même dans le JavaScript (`fetch('http://localhost:8080/auth/login')`) | Impossible d'exécuter l'application dans un conteneur, sur un serveur ou dans un cluster sans modifier le code |
| Secrets dans le code | Secret JWT écrit en clair dans les `application.properties` de la passerelle et d'`auth-service` ; mot de passe MySQL et secret JWT écrits en clair dans les fichiers de configuration | Configuration inutilisable dans un environnement partagé |
| Aucune résilience | Pas de sondes de santé, pas de redémarrage automatique, un seul exemplaire de chaque service, données MySQL liées à l'installation locale | Un processus qui plante reste arrêté ; une panne coupe l'application |
| Aucune automatisation | Pas de contrôle automatique à chaque modification, pas de livraison reproductible | Une régression de build n'est découverte qu'au prochain lancement manuel |
| Pas de déploiement cloud | Pas d'images, pas de registre, pas de cluster | L'application n'est accessible que depuis le poste du développeur |

### Réponses apportées par ce dépôt

| Problème | Solution |
|---|---|
| Démarrage manuel | Une seule commande : `docker compose up` ou `helm install` |
| Dépendances locales | Images Docker (build multi-stage, JRE 17 léger, utilisateur non-root) et MySQL en conteneur ou en StatefulSet |
| Adresses en dur | Configuration externalisée : variables d'environnement (`.env`), ConfigMap Kubernetes, valeurs Helm (`GATEWAY_URL`, `FRONTEND_ORIGIN`, URL des bases) |
| Secrets dans le code | `.env` ignoré par Git, Secret Kubernetes, secrets Helm fournis hors du dépôt, secret JWT d'au moins 32 caractères exigé par le chart |
| Aucune résilience | Deployments, trois sondes par pod, 2 réplicas pour `course-service`, StatefulSet et volume persistant pour MySQL, scénarios de panne prouvés |
| Aucune automatisation | Pipeline CI (build des images, validation de Compose) et pipeline CD (publication des images versionnées, déploiement AKS optionnel) |
| Pas de cloud | Registre Azure (ACR) configuré, `values-aks.yaml` et procédure AKS préparés |

---

## Stack technique

### Application

| Technologie | Utilité dans le projet |
|---|---|
| **Java 17** | Langage et plateforme d'exécution de tous les services |
| **Spring Boot 3.2.0** | Framework des microservices (API REST, configuration, démarrage) |
| **Spring Cloud Gateway 2023.0.0** | Passerelle unique : routage vers les services et filtre d'authentification JWT |
| **Spring Cloud Netflix Eureka** | Découverte de services en Docker Compose |
| **Spring Security et JWT** | Authentification sans état : `auth-service` émet les jetons, la passerelle les contrôle |
| **Spring Data JPA et Hibernate** | Accès aux données et création des tables (`ddl-auto=update`) |
| **WebFlux (Reactor)** | Appels réactifs entre services |
| **Spring Boot Actuator** | Endpoints de santé `/actuator/health/*` utilisés par les sondes Kubernetes |
| **Thymeleaf et JavaScript** | Interface web du `frontend-service` |
| **MySQL 8.0** | Base relationnelle : une base par service (`db_auth`, `db_students`, `db_courses`, `db_enrollments`) |
| **Maven** | Compilation et gestion des dépendances, exécuté dans le build Docker |

### Conteneurisation et orchestration

| Technologie | Utilité dans le projet |
|---|---|
| **Docker** | Un `Dockerfile` multi-stage par service : compilation avec Maven et JDK 17, puis image finale `eclipse-temurin:17-jre-alpine` avec un utilisateur non-root |
| **Docker Compose** | Lancement local de toute l'application (MySQL, Eureka, 6 services) avec ordre de démarrage garanti par des `healthcheck` |
| **Kubernetes (Minikube)** | Orchestration : Deployments, Services, StatefulSet, ConfigMap, Secret, Ingress, sondes de santé |
| **Ingress NGINX** | Porte d'entrée du cluster : `/` vers le frontend, `/auth`, `/students`, `/courses` et `/enrollments` vers la passerelle |
| **Helm 3** | Un chart unique pour déployer toute l'application, avec `values-minikube.yaml` et `values-aks.yaml`, ainsi que `upgrade` et `rollback` |
| **kubectl** | Pilotage et diagnostic du cluster |

### Automatisation et cloud

| Technologie | Utilité dans le projet |
|---|---|
| **GitHub Actions** | Pipelines CI et CD |
| **GitHub Container Registry (ghcr.io)** | Registre des images publiées par le pipeline CD |
| **Azure Container Registry (ACR)** | Registre Azure des images destinées à AKS, alimenté par `scripts/push-images.ps1` |
| **Azure Kubernetes Service (AKS)** | Cible cloud prévue (non validée : voir [État du projet](#état-du-projet-et-perspectives)) |
| **PowerShell** | Scripts de génération de secrets et de publication des images |
| **Git et GitHub** | Branches `feat/*`, pull requests, issues pour suivre chaque étape |

---

## Architecture

Vue détaillée du cluster Kubernetes, de la configuration, des secrets, de Helm et du bloc cloud :

![Architecture globale](docs/architecture.png)

### Parcours d'une requête

1. Le navigateur appelle `http://127.0.0.1` (sur Minikube, grâce à `minikube tunnel`) ou l'adresse publique de l'Ingress.
2. Le contrôleur **ingress-nginx** applique les règles de l'Ingress : `/` va à `frontend-service` (port 8084), et `/auth`, `/students`, `/courses`, `/enrollments` vont à `api-gateway` (port 8080).
3. La passerelle laisse passer `/auth/**` (connexion, inscription). Pour les autres routes, son filtre `JwtAuthFilter` vérifie le jeton : sans jeton valide, la réponse est `401`.
4. La passerelle transmet la requête au bon service par son nom DNS Kubernetes (par exemple `http://course-service:8082`). **Eureka n'est pas déployé sur Kubernetes** : le profil Spring `k8s` le désactive, car les Services Kubernetes assurent déjà la découverte.
5. Chaque service lit et écrit dans sa propre base, hébergée par le Service `mysql` (port 3306).

### Objets Kubernetes

| Objet | Nom | Rôle |
|---|---|---|
| Namespace | `student-enrollment` | Isole toutes les ressources du projet |
| Deployments (×6) | `frontend-service`, `api-gateway`, `auth-service`, `student-service`, `course-service` (2 réplicas), `enrollment-service` | Exécutent les applications et les relancent en cas de panne |
| Services (ClusterIP) | un par application, plus `mysql` | Noms DNS stables et répartition de charge entre pods |
| StatefulSet | `mysql` (pod `mysql-0`) | MySQL 8.0 avec identité stable |
| PersistentVolumeClaim | `mysql-data` (2 Gi) | Conserve les données après la suppression du pod |
| ConfigMap | `app-config` | Profil Spring `k8s` et URL de connexion aux bases |
| Secret | `app-secrets` | `DB_PASSWORD` et `JWT_SECRET` |
| Ingress | `student-enrollment-ingress` avec les manifestes `k8s/`, `student-enrollment` avec le chart Helm (classe `nginx` dans les deux cas) | Routage depuis l'extérieur |
| Sondes | startup, readiness, liveness | Spring Boot a 150 s pour démarrer, un pod prêt reçoit du trafic, un pod bloqué est redémarré |
| Ressources | requests 100m CPU et 256 Mi, limite 512 Mi | Évitent qu'un service consomme tout le nœud |

---

## Structure du projet

```
student-enrollment-system-deployment/
├── .github/workflows/
│   ├── ci.yml                    # CI : build des 7 images et validation de Compose
│   └── cd.yml                    # CD : publication des images et déploiement AKS optionnel
├── services/                     # Les 7 microservices, chacun avec son Dockerfile
│   ├── api-gateway/              # Passerelle et filtre JWT
│   ├── auth-service/             # Authentification
│   ├── student-service/
│   ├── course-service/
│   ├── enrollment-service/
│   ├── frontend-service/         # Thymeleaf et JavaScript
│   └── eureka-server/            # Utilisé seulement avec Docker Compose
├── docker-compose.yml            # Lancement local de toute l'application
├── .env.example                  # Modèle des variables (à copier en .env)
├── k8s/                          # Manifestes Kubernetes écrits à la main
│   ├── 00-namespace.yaml
│   ├── config/                   # ConfigMap
│   ├── mysql/                    # PVC, StatefulSet, Service
│   ├── apps/                     # Un Deployment et un Service par application
│   └── ingress.yaml
├── helm/student-enrollment/      # Chart Helm
│   ├── Chart.yaml
│   ├── values.yaml               # Valeurs par défaut
│   ├── values-minikube.yaml      # Images locales
│   ├── values-aks.yaml           # Images du registre ACR, Ingress Azure
│   └── templates/                # deployment, service, configmap, secret, mysql, ingress
├── scripts/
│   ├── create-secrets.ps1        # Secret Kubernetes aléatoire (méthode manifestes k8s/)
│   ├── helm-secrets.ps1          # Fichier de secrets Helm hors du dépôt
│   └── push-images.ps1           # Build et envoi des images vers ACR
└── docs/                         # Documentation, preuves et captures d'écran
```

Par rapport au projet initial, chaque service gagne un `Dockerfile` et un profil `application-k8s.properties` (Actuator, sondes), et sa configuration passe par des variables d'environnement.

---

## Pipelines CI/CD

```mermaid
flowchart LR
    A["Développeur"] -->|"git push, pull request"| B["GitHub"]
    B --> C{"CI - Docker"}
    C -->|"images construites, Compose valide"| D["Merge dans main"]
    D -->|"git tag v0.1.x"| E{"CD - Publier et déployer"}
    E --> F[("ghcr.io : 6 images")]
    E -.->|"DEPLOY_AKS = true, validation manuelle"| G["AKS avec Helm"]
```

### CI : `.github/workflows/ci.yml`

| | |
|---|---|
| **Déclencheurs** | Pull request vers `main`, push sur `main`, lancement manuel |
| **Travail 1** | Construit les **7 images** Docker en matrice (3 en parallèle, avec une seconde tentative après 60 s en cas d'échec réseau vers Maven Central) |
| **Travail 2** | Crée un `.env` factice et valide `docker-compose.yml` avec `docker compose config` |
| **Droits** | Lecture seule sur le dépôt |

Une pull request dont le build échoue ne doit pas être fusionnée.

### CD : `.github/workflows/cd.yml`

| | |
|---|---|
| **Déclencheurs** | Push d'un tag `v*.*.*` (par exemple `v0.1.1`), lancement manuel avec une version |
| **`prepare`** | Déduit la version (`v0.1.1` donne `0.1.1`) et le registre `ghcr.io/<propriétaire>` |
| **`publish`** | Construit et publie les **6 images** du chart sous `ghcr.io/<propriétaire>/student-enrollment/<service>:<version>` |
| **`deploy-aks`** | `helm upgrade --install` sur AKS, **ignoré tant que la variable `DEPLOY_AKS` n'est pas `true`**, avec validation manuelle (environnement `production`) |

**Publier une version :**
```powershell
git switch main
git pull
git tag v0.1.1
git push origin v0.1.1
```
Le suivi se fait dans l'onglet **Actions** de GitHub. Pour que d'autres machines puissent télécharger les images, passez chaque package en **Public** (profil GitHub, onglet *Packages*, *Package settings*).

**Activer le déploiement sur AKS** (une fois un cluster disponible), dans *Settings*, *Secrets and variables*, *Actions* :

| Type | Nom | Valeur |
|---|---|---|
| Secret | `AZURE_CREDENTIALS` | JSON d'un compte de service Azure (`az ad sp create-for-rbac --sdk-auth`) |
| Secret | `DB_PASSWORD` | Mot de passe MySQL |
| Secret | `JWT_SECRET` | Au moins 32 caractères |
| Variable | `AZURE_RESOURCE_GROUP` | Groupe de ressources du cluster |
| Variable | `AKS_CLUSTER_NAME` | Nom du cluster |
| Variable | `DEPLOY_AKS` | `true` |

Créez aussi un environnement `production` avec un *Required reviewer* (*Settings*, *Environments*) pour exiger une approbation avant chaque déploiement.

---

## Utiliser le projet après un clone

### Prérequis

| Outil | Utilisé pour |
|---|---|
| [Git](https://git-scm.com/) | Récupérer le dépôt |
| [Docker Desktop](https://www.docker.com/products/docker-desktop/) (Compose v2) | Images, Docker Compose, driver de Minikube. Allouer au moins 4 Go de RAM |
| [Minikube](https://minikube.sigs.k8s.io/) | Cluster Kubernetes local |
| [kubectl](https://kubernetes.io/docs/tasks/tools/) | Piloter le cluster |
| [Helm 3](https://helm.sh/docs/intro/install/) | Installer le chart |
| [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli) | Seulement pour ACR et AKS |
| PowerShell | Scripts et commandes de ce guide (écrits pour Windows PowerShell) |

JDK 17 et Maven **ne sont pas nécessaires** : la compilation se fait dans les images Docker. Prévoyez environ **8 Go de RAM** sur la machine, car sept applications Java et MySQL tournent en même temps.

```powershell
git clone https://github.com/asmaaaa01ab/student-enrollment-system-deployment.git
cd student-enrollment-system-deployment
```

Choisissez **une** méthode de déploiement :

| Méthode | Quand l'utiliser |
|---|---|
| [Docker Compose](#option-1--docker-compose) | Essayer l'application rapidement |
| [Minikube avec les manifestes `k8s/`](#option-2--minikube-avec-les-manifestes-k8s) | Comprendre chaque objet Kubernetes |
| [Minikube avec Helm](#option-3--minikube-avec-helm-recommandé) | Déployer toute l'application en une commande |
| [AKS](#option-4--aks-azure) | Déployer sur le cloud (procédure non validée) |

### Option 1 : Docker Compose

**1. Créer le fichier `.env`** 
```powershell
Copy-Item .env.example .env
```
Ouvrez `.env` et remplacez les valeurs :

| Variable | Rôle | Valeur par défaut |
|---|---|---|
| `DB_PASSWORD` | Mot de passe root de MySQL et des services (**obligatoire**) | à définir |
| `JWT_SECRET` | Clé de signature des jetons, **au moins 32 caractères** (**obligatoire**) | à définir |
| `GATEWAY_URL` | Adresse de l'API **vue par le navigateur** | `http://localhost:8080` |
| `FRONTEND_ORIGIN` | Adresse du site, autorisée par la passerelle (CORS) | `http://localhost:8084` |
| `JAVA_OPTS` | Options de la JVM | `-XX:MaxRAMPercentage=75.0` |

Sur un serveur distant, remplacez `localhost` dans `GATEWAY_URL` et `FRONTEND_ORIGIN` par l'IP ou le domaine du serveur.

**2. Construire et démarrer**
```powershell
docker compose up -d --build
docker compose ps
```
Le premier démarrage dure plusieurs minutes (téléchargement de Maven et des images).

**3. Utiliser l'application**

| Adresse | Contenu |
|---|---|
| http://localhost:8084 | Interface web |
| http://localhost:8080 | API (passerelle) |
| http://localhost:8761 | Tableau de bord Eureka |

**4. Commandes utiles**
```powershell
docker compose logs -f api-gateway     # suivre les logs d'un service
docker compose down                    # arrêter (données conservées)
docker compose down -v                 # arrêter et supprimer les données MySQL
```

### Option 2 : Minikube avec les manifestes `k8s/`

Cette méthode applique les fichiers du dossier `k8s/` étape par étape. Elle ne doit pas être mélangée avec Helm sur le même namespace.

**1. Démarrer le cluster et activer l'Ingress**
```powershell
minikube start --driver=docker --memory=4096 --cpus=2
kubectl config current-context        # doit afficher : minikube
minikube addons enable ingress
kubectl get pods -n ingress-nginx     # le contrôleur doit être 1/1 Running
```

**2. Construire les images et les charger dans Minikube**

Minikube ne voit pas les images de Docker Desktop : il faut les lui charger.
```powershell
$services = "api-gateway","auth-service","student-service","course-service","enrollment-service","frontend-service"
foreach ($s in $services) {
    docker build -t student-enrollment/${s}:dev services/$s
    minikube image load student-enrollment/${s}:dev
}
docker pull mysql:8.0
minikube image load mysql:8.0
```

**3. Déployer les fondations : namespace, secrets, configuration, MySQL**
```powershell
kubectl apply -f k8s/00-namespace.yaml
powershell -ExecutionPolicy Bypass -File .\scripts\create-secrets.ps1
kubectl apply -f k8s/config/configmap.yaml
kubectl apply -f k8s/mysql/
kubectl rollout status statefulset/mysql -n student-enrollment
```
`create-secrets.ps1` génère des mots de passe aléatoires directement dans le cluster. Il ne fait rien si le Secret existe déjà, pour ne pas désynchroniser le mot de passe de MySQL.

**4. Déployer les services et l'Ingress**
```powershell
kubectl apply -f k8s/apps/
kubectl apply -f k8s/ingress.yaml
kubectl get pods -n student-enrollment -w
```
Au premier démarrage, certains services peuvent redémarrer une ou deux fois (`CrashLoopBackOff`) le temps que MySQL soit prêt : c'est normal. Attendez que les 8 pods soient `1/1 Running`.

**5. Ouvrir l'application**

Dans un terminal PowerShell **laissé ouvert** :
```powershell
minikube tunnel
```
Puis ouvrez **http://127.0.0.1**. Test rapide :
```powershell
curl.exe -I http://127.0.0.1/          # 302 vers /login
curl.exe -I http://127.0.0.1/courses   # 401 : la passerelle exige un jeton
```

### Option 3 : Minikube avec Helm (recommandé)

Le chart `helm/student-enrollment` déploie les **6 services, MySQL, la ConfigMap, le Secret et l'Ingress** avec une seule commande. Les 6 services sont décrits une fois dans `values.yaml` (nom, image, port, réplicas), et les modèles les répètent avec une boucle `range`.

| Fichier | Usage |
|---|---|
| `values.yaml` | Valeurs par défaut : services, sondes, ressources, MySQL, Ingress |
| `values-minikube.yaml` | Images locales `student-enrollment/<service>:dev`, `gatewayUrl: http://127.0.0.1` |
| `values-aks.yaml` | Images du registre ACR, `gatewayUrl` vide, Ingress géré par Azure |

| Paramètre | Rôle |
|---|---|
| `secrets.dbPassword` | Mot de passe MySQL (**obligatoire**) |
| `secrets.jwtSecret` | Secret JWT, **au moins 32 caractères** (**obligatoire**) |
| `global.imageRegistry`, `global.imageTag` | Registre et version des images |
| `gatewayUrl` | Adresse de l'API vue par le navigateur (vide : même adresse que le site) |
| `services.<nom>.replicas` | Nombre de réplicas d'un service |
| `mysql.storage` | Taille du volume MySQL (2Gi par défaut) |

Les mots de passe ne sont **jamais** dans le chart. Si l'un manque, ou si le secret JWT fait moins de 32 caractères, `helm install` s'arrête avec un message explicite.

**1. Préparer le cluster** : étapes 1 et 2 de l'option 2 (démarrage de Minikube, Ingress, images chargées).

**2. Générer les secrets** dans un fichier **hors du dépôt** (`$HOME\helm-secrets.yaml`), à conserver pour les mises à jour :
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\helm-secrets.ps1
```

**3. Vérifier le chart**
```powershell
helm lint helm/student-enrollment -f $HOME\helm-secrets.yaml
```
Résultat attendu : `1 chart(s) linted, 0 chart(s) failed`.

**4. Installer** (si vous aviez utilisé l'option 2, supprimez d'abord le namespace avec `kubectl delete namespace student-enrollment`)
```powershell
helm install student-enrollment helm/student-enrollment `
  -n student-enrollment --create-namespace `
  -f helm/student-enrollment/values-minikube.yaml `
  -f $HOME\helm-secrets.yaml
helm list -n student-enrollment
kubectl get pods -n student-enrollment
```
Le statut doit être `deployed` et les 8 pods `1/1 Running`. Lancez `minikube tunnel` dans un terminal ouvert, puis ouvrez **http://127.0.0.1**.

**5. Mettre à jour puis revenir en arrière**
```powershell
# course-service passe de 2 à 3 réplicas
helm upgrade student-enrollment helm/student-enrollment -n student-enrollment `
  --reuse-values --set services.course-service.replicas=3
helm history student-enrollment -n student-enrollment

# retour à la révision 1
helm rollback student-enrollment 1 -n student-enrollment
```
`--reuse-values` conserve les mots de passe déjà enregistrés. Le rollback crée une **nouvelle révision** identique à la première : Helm ne remonte pas dans l'historique.

**6. Désinstaller**
```powershell
helm uninstall student-enrollment -n student-enrollment
kubectl delete namespace student-enrollment    # supprime aussi le volume MySQL
```

> Si `helm.exe` est bloqué par une stratégie de sécurité Windows, Helm peut être exécuté dans un conteneur `alpine/helm` : voir [docs/07-helm.md](docs/07-helm.md).

### Option 4 : AKS (Azure)

> **Statut : procédure préparée, non validée sur un cluster réel.**
> La création du cluster AKS a été **refusée à cause des limites de l'abonnement Azure for Students** (quotas). Le registre ACR, les images versionnées et `values-aks.yaml` sont prêts, mais les commandes ci-dessous n'ont pas pu être testées de bout en bout.

**Prérequis** : un abonnement dont les quotas autorisent au moins **4 vCPU et 8 Go de RAM** au total.
```powershell
az login
az vm list-usage --location westeurope --output table     # vérifier les quotas disponibles
```

**1. Créer le groupe de ressources et le registre ACR** (le nom du registre est unique dans Azure : minuscules et chiffres)
```powershell
az group create --name rg-student-enrollment --location westeurope
az acr create --resource-group rg-student-enrollment --name <registre> --sku Basic
```

**2. Publier les images dans ACR** avec le script du dépôt
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\push-images.ps1 -Registry <registre> -Tag 0.1.0
```
Le script se connecte au registre, construit les 6 images, les nomme `<registre>.azurecr.io/student-enrollment/<service>:0.1.0` et les envoie.

**3. Créer le cluster AKS** relié au registre, avec l'Ingress géré par Azure (celui que vise `values-aks.yaml`)
```powershell
az aks create --resource-group rg-student-enrollment --name aks-student-enrollment `
  --node-count 2 --node-vm-size <taille-autorisée> `
  --attach-acr <registre> --enable-app-routing --generate-ssh-keys
az aks get-credentials --resource-group rg-student-enrollment --name aks-student-enrollment
kubectl get nodes
```

**4. Installer l'application**
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\helm-secrets.ps1
helm install student-enrollment helm/student-enrollment `
  -n student-enrollment --create-namespace `
  -f helm/student-enrollment/values-aks.yaml `
  --set global.imageRegistry=<registre>.azurecr.io `
  -f $HOME\helm-secrets.yaml
kubectl get pods -n student-enrollment
kubectl get ingress -n student-enrollment      # adresse publique de l'application
```
Dans `values-aks.yaml`, `gatewayUrl` est **vide** : le navigateur appelle la même adresse que le site (l'IP publique de l'Ingress). Ne laissez jamais `http://127.0.0.1` sur AKS.

**5. Supprimer les ressources pour éviter des frais**
```powershell
az group delete --name rg-student-enrollment --yes --no-wait
```

**Point d'attention :** un disque Azure contient un dossier `lost+found` à sa racine. Vérifiez le montage du volume MySQL au premier démarrage, car MySQL refuse d'initialiser un répertoire de données non vide.

### Premiers pas dans l'application

1. Ouvrez l'application, puis **créez un compte** et **connectez-vous**.
2. Sur la page d'accueil, saisissez votre **CNIE** et cliquez sur **Search** : la liste des cours s'affiche.
3. Cliquez sur **Enroll** pour vous inscrire à un cours : il apparaît dans **My Enrollments**, où la croix l'annule.

**Routes de l'API** (toutes via la passerelle) :

| Route | Accès |
|---|---|
| `POST /auth/register`, `POST /auth/login` | Publiques |
| `/students`, `/courses`, `/enrollments` | Jeton JWT obligatoire (`Authorization: Bearer <jeton>`), sinon `401` |

### Ajouter des cours

L'interface n'a pas de formulaire de création de cours : on les ajoute par l'API (`POST /courses` avec un jeton) ou directement dans la base `db_courses`.

```powershell
# Docker Compose
docker exec -it mysql mysql -uroot -p db_courses

# Kubernetes (Minikube)
kubectl exec -it mysql-0 -n student-enrollment -- sh -c 'mysql -uroot -p$MYSQL_ROOT_PASSWORD db_courses'
```
```sql
INSERT INTO courses (title, description, credits) VALUES
('Cloud computing', 'Concepts IaaS, PaaS et SaaS, conteneurs et services managés.', 4),
('Réseaux informatiques', 'Modèle OSI, TCP/IP, routage et DNS.', 4);
```
La table `courses` contient les colonnes `id` (auto-incrément), `title`, `description` et `credits`. Elle est créée au premier démarrage de `course-service`.

---

## Preuve de redémarrage

Quatre scénarios de panne ont été joués sur le déploiement Helm (Minikube) et documentés avec des captures d'écran :

| Scénario | Résultat |
|---|---|
| Suppression d'un pod `course-service` | Le Deployment recrée le pod ; l'autre réplica continue de répondre |
| Plantage du processus (`kill 1`) | Le conteneur redémarre dans le même pod, `RESTARTS` passe à 1 |
| Sonde liveness en échec (`kubectl patch`) | Kubernetes redémarre le conteneur en boucle, puis le service redevient stable après correction |
| Suppression de `mysql-0` | Le StatefulSet recrée le pod avec le même PVC : les données sont conservées |

- **Déploiement Helm (Minikube)** : [docs/preuve-redemarrage-helm.md](docs/preuve-redemarrage-helm.md)
- Manifestes `k8s/` (Minikube) : [docs/preuve-redemarrage.md](docs/preuve-redemarrage.md)

---

## État du projet et perspectives

| Élément | État |
|---|---|
| Docker Compose | Opérationnel |
| Minikube avec manifestes `k8s/` | Opérationnel (8 pods) |
| Minikube avec Helm, upgrade et rollback | Opérationnel |
| CI (GitHub Actions) | Opérationnelle |
| CD : publication des images sur ghcr.io | En place, déclenchée par un tag `v*.*.*` |
| CD : déploiement sur AKS | Prêt, désactivé (`DEPLOY_AKS`) |
| AKS | **Non validé** : création du cluster refusée par les limites de l'abonnement Azure for Students |

**Pistes d'amélioration :**
- Déployer sur AKS dès qu'un abonnement avec des quotas suffisants est disponible, puis activer le job `deploy-aks`.
- Ajouter des tests automatisés (unitaires et d'intégration) dans la CI : les images sont aujourd'hui construites avec `-DskipTests`.
- Ajouter le HTTPS (certificat TLS sur l'Ingress) et une mise à l'échelle automatique (HorizontalPodAutoscaler).
- Superviser le cluster (Prometheus et Grafana).

---

## Documentation détaillée

| Document | Contenu |
|---|---|
| [docs/03-kubernetes-fondations.md](docs/03-kubernetes-fondations.md) | Namespace, ConfigMap, Secret, MySQL (PVC, StatefulSet, Service) |
| [docs/04-deploiement-services.md](docs/04-deploiement-services.md) | Déploiement des 6 services et sondes de santé |
| [docs/06-ingress.md](docs/06-ingress.md) | Ingress et accès depuis le navigateur |
| [docs/07-helm.md](docs/07-helm.md) | Chart Helm, upgrade et rollback |
| [docs/preuve-redemarrage.md](docs/preuve-redemarrage.md) | Preuve de redémarrage sur les manifestes `k8s/` |
| [docs/preuve-redemarrage-helm.md](docs/preuve-redemarrage-helm.md) | Preuve de redémarrage sur le déploiement Helm |

## Dépôts liés

| Dépôt | Contenu |
|---|---|
| [student-enrollment-system-final](https://github.com/asmaaaa01ab/student-enrollment-system-final) | Projet initial : développement des 7 microservices |
| [student-enrollment-system-deployment](https://github.com/asmaaaa01ab/student-enrollment-system-deployment) | Ce dépôt : conteneurisation, Kubernetes, Helm, CI/CD |