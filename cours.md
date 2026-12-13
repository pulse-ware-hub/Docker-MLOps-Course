# 6. Orchestrer la stack avec Compose

Faisons le compte de ce que vous tapez à chaque fois que vous voulez lancer Sillage. 
Une commande pour créer le réseau, s'il n'existe pas. Une commande pour lancer Qdrant, avec son volume et son réseau. Une commande pour lancer l'API, avec son volume, son réseau, sa variable d'environnement et sa publication de port.  
Le tout dans le bon ordre, en n'oubliant aucun argument, et en recommençant à la moindre modification.  
Vous avez sans doute déjà fait une faute de frappe dans un nom de volume, ou lancé l'API avant Qdrant.

Cette façon de travailler ne passe pas l'échelle, et personne ne travaille ainsi. 
Toute cette description, le réseau, les volumes, les services, les variables, les ports, tient dans un seul fichier qui se lance avec une seule commande.  
C'est le but de Docker Compose, et c'est probablement l'outil que vous utiliserez le plus au quotidien, dans ce cours comme dans les suivants.

Compose ne fait rien que vous ne sachiez déjà faire à la main, et c'est important de le comprendre : il ne cache aucune magie, il décrit dans un fichier lisible ce que vous faisiez jusqu'ici en plusieurs commandes.  
Tout ce que vous avez appris, les réseaux du chapitre 3, les volumes du chapitre 4, le `HEALTHCHECK` du chapitre 5, va se retrouver là, sous une forme déclarative.  
À la fin de ce chapitre, la stack complète de Sillage se lancera d'un seul `docker compose up`, le problème d'ordre de démarrage que vous contournez depuis le chapitre 2 sera réglé pour de bon, et vous saurez brancher l'API sur un modèle local ou sur un modèle distant sans reconstruire la moindre image.

## 1. Le principe

Docker Compose lit un fichier, `compose.yaml` par convention, qui décrit un ensemble de conteneurs et leurs relations.  
Une commande, `docker compose up`, lit ce fichier et met tout en place ; une autre, `docker compose down`, défait tout proprement.

Le fichier s'est longtemps appelé `docker-compose.yml`, et vous verrez ce nom partout. 
Le nom moderne est `compose.yaml`, plus court, et c'est celui que la documentation recommande aujourd'hui. Les deux fonctionnent, Compose les reconnaît tous les deux. 
Ce cours utilise `compose.yaml`.

Le point le plus important à saisir, et il vous fait gagner tout ce que le chapitre 3 vous a coûté, est que Compose crée automatiquement un réseau dédié pour la stack.  
Tous les services d'un même fichier Compose se retrouvent sur ce réseau, se joignent par leur nom de service, et bénéficient donc du DNS interne sans que vous ayez rien à demander.  
Le piège du réseau bridge par défaut, celui qui vous avait fait perdre une demi-heure au chapitre 3, n'existe tout simplement pas avec Compose.  
C'est d'ailleurs pour cela que beaucoup de gens ne l'ont jamais rencontré, et sont désemparés le jour où ils lancent un conteneur à la main.

## 2. Une première stack minimale

Repartons du projet, et construisons le fichier Compose par étapes.

Placez-vous sur la branche du chapitre

```bash
git checkout chapitre-06
```

Créez un fichier `compose.yaml` avec ce contenu minimal

```yaml
services:
  qdrant:
    image: qdrant/qdrant:v1.18.2
    volumes:
      - qdrant-storage:/qdrant/storage

  api:
    build: .
    ports:
      - "8000:8000"
    environment:
      QDRANT_URL: http://qdrant:6333
    volumes:
      - hf-cache:/home/appuser/.cache/huggingface

volumes:
  qdrant-storage:
  hf-cache:
```

Ce fichier tient en vingt lignes, et il décrit exactement la stack que vous montiez en trois commandes. 
Reprenons ses éléments.

La clé services contient un bloc par conteneur, ici qdrant et api. 
Le nom de chaque service devient son nom sur le réseau, ce qui explique que l'API joigne Qdrant sur `http://qdrant:6333` : qdrant est le nom du service, et le DNS de Compose le résout.

Pour Qdrant, image désigne l'image à télécharger, exactement comme un `docker pull`. 
Pour l'API, on trouve à la place `build: .`, qui demande à Compose de construire l'image à partir du Dockerfile du dossier courant, celui que vous avez écrit au chapitre 5.  
C'est une distinction sur laquelle nous reviendrons longuement, car elle sépare le développement de la production.

Les ports reprennent la publication du chapitre 3, avec la même lecture hôte vers conteneur. 
Notez que seule l'API publie un port : Qdrant n'en publie aucun, puisqu'il n'est joint que par l'API sur le réseau commun. 
C'est la dissymétrie que nous avions justifiée au chapitre 3, exprimée ici de façon déclarative.

Les environment définissent les variables, comme le `-e` de la ligne de commande. 
Les volumes au niveau de chaque service montent les volumes, et la section volumes en bas du fichier les déclare, ce qui remplace vos `docker volume create`.

Lancez la stack

```bash
docker compose up -d
```

Compose construit l'image de l'API, télécharge celle de Qdrant, crée le réseau, crée les volumes, et démarre les deux conteneurs, le tout d'une commande. Le `-d` détache, comme pour un conteneur.

Observez ce qui tourne

```bash
docker compose ps
docker compose logs -f api
```

Notez que ces commandes sont les cousines de celles du chapitre 2, préfixées par compose, et qu'elles s'appliquent à la stack entière. 
Interrompez le suivi des logs avec Ctrl+C.

Vérifiez que Sillage fonctionne, puis arrêtez tout

```bash
curl -s http://localhost:8000/health
docker compose down
```

Le `docker compose down` arrête et supprime les conteneurs et le réseau, mais conserve les volumes, conformément à ce que vous avez appris au chapitre 4.  
Vos données survivent à un down, et il faut un `docker compose down -v` explicite pour les effacer, ce qu'il faut manier avec la même prudence que `docker volume prune`.

## 3. L'ordre de démarrage

Nous arrivons au problème qui nous suit depuis le chapitre 2, celui de l'API qui démarre avant que Qdrant ne soit prêt et se plaint de ne pas le joindre.

Une première réponse, insuffisante, consiste à déclarer que l'API dépend de Qdrant :

```yaml
  api:
    depends_on:
      - qdrant
```

Cela garantit que Qdrant démarre avant l'API. Mais démarrer n'est pas être prêt, et c'est toute la nuance. 
Le conteneur Qdrant peut être lancé, son processus vivant, alors que le service à l'intérieur met encore quelques secondes à accepter des connexions. 
L'API démarre donc pendant ce battement, tente de joindre un Qdrant pas encore prêt, et échoue. 
Vous connaissez cette distinction : c'est celle du chapitre 2 entre un conteneur qui tourne et une application qui répond.

La vraie solution utilise le `HEALTHCHECK`. 
Vous en avez écrit un dans le Dockerfile de l'API au chapitre 5 ; nous allons en définir un pour Qdrant directement dans le fichier Compose, puis demander à l'API d'attendre non pas que Qdrant démarre, mais qu'il soit en bonne santé.

Enrichissez le fichier `compose.yaml`

```yaml
services:
  qdrant:
    image: qdrant/qdrant:v1.18.2
    volumes:
      - qdrant-storage:/qdrant/storage
    healthcheck:
      test: ["CMD-SHELL", "bash -c ':> /dev/tcp/127.0.0.1/6333' || exit 1"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 10s

  api:
    build: .
    ports:
      - "8000:8000"
    environment:
      QDRANT_URL: http://qdrant:6333
    volumes:
      - hf-cache:/home/appuser/.cache/huggingface
    depends_on:
      qdrant:
        condition: service_healthy

volumes:
  qdrant-storage:
  hf-cache:
```

La différence tient dans le `condition: service_healthy`. 
L'API n'attend plus que Qdrant démarre, elle attend qu'il déclare être en bonne santé, ce que Compose détermine grâce au healthcheck.  
Le healthcheck ici teste que le port 6333 accepte une connexion, en utilisant une astuce du shell qui ouvre une connexion réseau sans avoir besoin d'installer d'outil supplémentaire.

> Le HEALTHCHECK du chapitre 5 prend tout son sens
> 
> Vous aviez écrit un `HEALTHCHECK` dans le Dockerfile de l'API. 
> Il rend l'API elle-même utilisable comme dépendance : 
> - un autre service, 
> - un test, 
> - un frontend pourrait déclarer `depends_on: api: condition: service_healthy` et attendre proprement que l'API soit prête, exactement comme l'API attend Qdrant. 
> Un healthcheck n'est pas une coquetterie, c'est ce qui rend un service composable. 
> C'est un réflexe à généraliser : toute image que vous livrez gagne à savoir dire si elle va bien.

Relancez la stack et observez l'ordre

```bash
docker compose up -d
docker compose ps
```

La colonne d'état vous montre Qdrant passer par health: starting puis healthy, et l'API ne démarrer qu'ensuite.  
Le problème d'ordre de démarrage que vous contourniez à la main depuis plusieurs chapitres est réglé, de façon déclarative.

## 4. Sortir la configuration du fichier

Un fichier Compose gagne à ne pas contenir de valeurs codées en dur, pour deux raisons : on veut le même fichier en développement et en production avec des réglages différents, et on ne veut jamais y écrire de secret.

Compose lit automatiquement un fichier `.env` du dossier courant, et remplace dans le fichier Compose toute expression de la forme `${VARIABLE}` par la valeur correspondante.

Créez un fichier `.env`

```text
QDRANT_URL=http://qdrant:6333
API_PORT=8000
```

Utilisez ces variables dans le fichier Compose

```yaml
  api:
    build: .
    ports:
      - "${API_PORT}:8000"
    environment:
      QDRANT_URL: ${QDRANT_URL}
```

Le fichier Compose décrit désormais une structure, et le `.env` fournit les valeurs. Le même fichier Compose peut servir dans plusieurs environnements en changeant seulement le `.env`, qui n'est jamais committé, ce que votre `.dockerignore` et votre `.gitignore` doivent d'ailleurs garantir.

Ne confondez pas les deux usages du mot « env ». Le fichier `.env` lu par Compose sert à interpoler des valeurs dans le fichier `compose.yaml` lui-même.  
La clé `env_file` d'un service, elle, injecte un fichier de variables dans le conteneur au démarrage. 
Ce sont deux mécanismes distincts, souvent confondus, et il est utile de savoir lequel fait quoi.

## 5. Les secrets

Le `.env` règle la configuration ordinaire. 
Il ne règle pas les secrets, et nous allons voir pourquoi, puis comment faire correctement. 
Ce point prend toute son importance dans un instant, quand nous brancherons l'API sur un modèle distant qui exige une clé d'API.

Le réflexe naturel est de passer un secret comme une variable d'environnement ordinaire. 
C'est une mauvaise idée, et elle est mesurable.

Constatez la fuite. 
Lancez un conteneur avec un faux secret en variable d'environnement, puis inspectez-le

```bash
docker container run -d --name fuite \
  -e API_KEY=ceci-est-un-secret \
  qdrant/qdrant:v1.18.2

docker inspect fuite | jq '.[0].Config.Env'
docker container rm -f fuite
```

Le **secret apparaît en clair** dans l'inspection du conteneur. 
Toute personne ayant accès au démon Docker peut le lire, il se retrouve dans les journaux d'inspection, et il traîne dans l'environnement de tous les processus du conteneur. 

**Une variable d'environnement n'est pas un endroit sûr pour un secret**.

Compose propose un mécanisme dédié, les secrets, qui monte le secret comme un fichier lisible uniquement à l'intérieur du conteneur, et jamais exposé dans la configuration.

Créez un fichier contenant votre secret, ici la future clé du modèle distant

```bash
echo "valeur-de-la-cle" > groq_api_key.txt
```

Déclarez ce secret dans le fichier Compose et donnez-y accès au service qui en a besoin

```yaml
services:
  api:
    build: .
    secrets:
      - groq_api_key

secrets:
  groq_api_key:
    file: ./groq_api_key.txt
```

Le **secret** est alors disponible dans le conteneur **sous la forme d'un fichier**, `/run/secrets/groq_api_key`, que l'application lit.  

Il n'apparaît nulle part dans `docker inspect`, il n'est pas dans l'environnement, et le fichier source `groq_api_key.txt` est exclu du dépôt par le `.gitignore`. 

C'est la **manière propre de manipuler un secret**, et vous en aurez l'usage à la section suivante.

Le mécanisme des secrets de Compose reste local et relativement simple. 
En production réelle, la gestion des secrets s'appuie sur des outils dédiés, coffres-forts et gestionnaires de secrets fournis par les plateformes d'orchestration ou le cloud.  

Le principe que vous apprenez ici reste valable partout : **un secret ne se traite jamais comme une variable ordinaire**, il transite par **un canal prévu pour lui**.

## 6. Les profiles

Il reste à traiter le point le plus riche du chapitre. 
Sillage possède un endpoint `/digest`, qui produit un résumé d'une sélection d'articles à l'aide d'un modèle de langage.  
Tout le monde n'a pas besoin de cette fonctionnalité, elle consomme des ressources, et on veut pouvoir l'activer à la demande plutôt que de l'imposer.

**Les profiles** répondent exactement à ce besoin. Un service marqué d'un profile n'est démarré que si ce profile est explicitement activé, ce qui permet de faire cohabiter dans un seul fichier une stack de base et des extensions optionnelles.

Nous allons nous en servir pour offrir deux manières de faire fonctionner `/digest`, sans rien changer à l'image de l'API. 

**C'est le coeur pédagogique de ce chapitre**, alors prenons le temps de poser le décor.

L'API a besoin de parler à un modèle de langage. 

Ce modèle peut vivre à deux endroits :

- en local, exécuté sur votre machine par Docker lui-même, sans aucune inscription ni clé, au prix de quelques ressources ;
- à distance, chez un fournisseur qui expose une API, ce qui ne consomme aucune ressource locale mais exige une clé d'API.

Le point remarquable, celui qui porte le message central du cours, est que ces deux options se présentent de la même façon à l'application.  

Les deux exposent une API compatible avec le standard du domaine, si bien que du point de vue du code, passer de l'une à l'autre ne change qu'une adresse et une clé.
 
L'image de l'API, elle, ne change pas d'un octet. Vous allez le vérifier.

### Option locale : Docker Model Runner et Compose Models

Docker sait désormais exécuter un modèle de langage lui-même, sans que vous ayez à construire un conteneur pour cela.  

La fonctionnalité s'appelle **Docker Model Runner**, et Compose sait la piloter directement via un élément `models`.

### Fonctionnalité récente, à vérifier selon votre version

> L'élément **models** de Compose et **Docker Model Runner** sont des ajouts récents à l'écosystème. 
> Ils demandent une version à jour de Docker Compose, au minimum la **2.38**. 
> Sur une autre machine tournant sous Docker Engine sans Docker Desktop, 
> le moteur d'inférence s'installe par un paquet dédié, `sudo apt-get install docker-model-plugin`, et se vérifie avec `docker model version`.  
> Cette partie du chapitre est donc, plus que les autres, susceptible d'évoluer, et il faut la lire en gardant un oeil sur la documentation officielle.

Vérifiez que Model Runner est disponible sur votre machine

```bash
docker model version
```

L'activer dans docker desktop :
```bash
docker desktop enable model-runner
```

Créez une variante du fichier Compose pour le modèle local, `compose.local.yaml`

```yaml
services:
  api:
    build: .
    ports:
      - "${API_PORT}:8000"
    environment:
      QDRANT_URL: ${QDRANT_URL}
      HF_HUB_DISABLE_XET: "1"
    volumes:
      - hf-cache:/home/appuser/.cache/huggingface
    depends_on:
      qdrant:
        condition: service_healthy
    models:
      digest-model:
        endpoint_var: DIGEST_URL
        model_var: DIGEST_MODEL
    profiles:
      - digest-local

  qdrant:
    image: qdrant/qdrant:v1.18.2
    volumes:
      - qdrant-storage:/qdrant/storage
    healthcheck:
      test: ["CMD-SHELL", "bash -c ':> /dev/tcp/127.0.0.1/6333' || exit 1"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 10s

models:
  digest-model:
    model: ai/smollm2
    context_size: 2048

volumes:
  qdrant-storage:
  hf-cache:
```

Trois choses méritent l'attention:

- L'élément models en bas du fichier déclare le modèle à utiliser, ici `ai/smollm2`, un modèle volontairement minuscule choisi pour tenir sans peine sur votre machine.  
- Le bloc models dans le service api déclare que ce service utilise ce modèle, et demande à Compose d'injecter dans le conteneur deux variables, l'adresse du modèle et son nom, sous les noms `DIGEST_URL` et `DIGEST_MODEL` que l'application sait lire.  
- Enfin, le service api porte un profile `digest-local`, donc il ne démarrera que si on active ce profile.

Lancez la stack avec le profile local

```bash
docker compose -f compose.local.yaml --profile digest-local up -d

ou 
docker compose -f compose.local.yaml --profile digest-local up -d --wait
```

--wait attend que l'API soit prête avant de rendre la main, ce qui évite que le curl suivant échoue. 
Le premier lancement télécharge le modèle et prend donc plus de temps.

Compose télécharge le modèle, démarre le moteur d'inférence, injecte son adresse dans l'API, et lance la stack complète. 
Le premier démarrage prend un peu de temps, le modèle devant être téléchargé.

Essayez le résumé

```bash
curl -s -X POST http://localhost:8000/index | jq
curl -s -X POST http://localhost:8000/digest \
  -H "Content-Type: application/json" \
  -d '{"query": "la voiture electrique en ville", "limit": 3}' | jq
```

L'API cherche les articles pertinents, puis en produit un résumé à l'aide du modèle qui tourne localement, dans un conteneur géré par Docker. 
Vous n'avez écrit aucune ligne de code pour cela, et aucune image n'a été modifiée.

Arrêtez la stack

```bash
docker compose -f compose.local.yaml --profile digest-local down
```

### Option distante : un fournisseur en ligne

Passons maintenant au modèle distant, et observons ce qui change réellement.

Le modèle ne tourne plus sur votre machine mais chez un fournisseur, joint par une adresse et authentifié par une clé.  
Cette clé est un secret, un vrai cette fois, et vous savez depuis la section 5 comment le manipuler.

Cette option suppose de disposer d'une clé auprès d'un fournisseur exposant une API compatible avec le standard du domaine. 
Ces fournisseurs offrent en général un niveau gratuit suffisant pour ce TP. 
La clé n'a pas à être déposée sur votre machine hébergée de façon durable : elle est jetable, et vous pouvez la révoquer après l'exercice.  

Si vous préférez ne pas créer de compte, l'option locale de la section précédente suffit amplement à comprendre la leçon, et vous pouvez lire cette section sans l'exécuter.

Déposez votre clé dans le fichier de secret

```bash
echo "votre-cle-api" > groq_api_key.txt
```

Créez `compose.remote.yaml`

```yaml
services:
  api:
    build: .
    ports:
      - "${API_PORT}:8000"
    environment:
      QDRANT_URL: ${QDRANT_URL}
      HF_HUB_DISABLE_XET: "1"
      DIGEST_URL: https://api.groq.com/openai/v1
      DIGEST_MODEL: openai/gpt-oss-20b
    secrets:
      - groq_api_key
    volumes:
      - hf-cache:/home/appuser/.cache/huggingface
    depends_on:
      qdrant:
        condition: service_healthy
    profiles:
      - digest-remote

  qdrant:
    image: qdrant/qdrant:v1.18.2
    volumes:
      - qdrant-storage:/qdrant/storage
    healthcheck:
      test: ["CMD-SHELL", "bash -c ':> /dev/tcp/127.0.0.1/6333' || exit 1"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 10s

secrets:
  groq_api_key:
    file: ./groq_api_key.txt

volumes:
  qdrant-storage:
  hf-cache:
```

Regardez ce fichier à côté du précédent, et mesurez ce qui a changé. 
Le service api n'a plus de bloc models, l'adresse et le nom du modèle sont maintenant des variables pointant vers le fournisseur distant, et une clé est fournie proprement via secrets. Le reste est identique. 

Surtout, l'image de l'API n'a pas bougé, c'est le même `build: .`, la même image, le même digest.

Lancez la stack avec le profile distant

```bash
docker compose -f compose.remote.yaml --profile digest-remote up -d
curl -s -X POST http://localhost:8000/index | jq
curl -s -X POST http://localhost:8000/digest \
  -H "Content-Type: application/json" \
  -d '{"query": "la voiture electrique en ville", "limit": 3}' | jq
```

Le résumé fonctionne à l'identique, sauf qu'il est maintenant produit par un modèle distant, sans consommer les ressources de votre machine.

### Le message central du cours, rendu physique

Vous venez de faire tourner la même application contre deux modèles radicalement différents, l'un local et exécuté par Docker, l'autre distant et hébergé ailleurs, sans reconstruire l'image une seule fois. 
Le comportement a changé, la configuration a changé, l'artefact n'a pas bougé.

C'est exactement ce que nous répétons depuis le premier chapitre : la configuration sort de l'image.  
Une image bien construite est un artefact figé, et c'est la configuration qui l'adapte à son environnement, en développement, en test ou en production.  
Cette idée est le pivot du chapitre 7, où nous verrons qu'une image testée en intégration continue est promue vers la production sans jamais être reconstruite. 
Vous venez d'en faire la démonstration à petite échelle.

Arrêtez la stack

```bash
docker compose -f compose.remote.yaml --profile digest-remote down
```

## 7. build contre image, le dernier pas vers la production

Une dernière notion, qui fait la transition vers le chapitre suivant.

Depuis le début de ce chapitre, le service api utilise `build: .`, qui construit l'image à partir du Dockerfile local. 
C'est parfait en développement : vous modifiez le code, vous relancez, Compose reconstruit. 
Mais ce n'est pas ainsi qu'on procède en production.

En production, on ne construit pas, on consomme une image déjà construite, testée et publiée. 
Le service ressemblerait alors à ceci :

```yaml
  api:
    image: ghcr.io/datascientest/sillage-api:1.0.0
```

Au lieu de `build: .`, une clé image qui désigne une image publiée sur un registre. 
La stack ne sait alors plus compiler, elle sait seulement télécharger et exécuter un artefact figé. 
C'est très exactement la distinction que nous avons faite au chapitre 1 sur le schéma directeur, entre la partie gauche, où l'on construit, et la partie droite, où l'on exécute ce qui a été construit.

Cette bascule, de build vers image, est le sujet du chapitre 7. 
Nous y verrons comment une image passe du statut de chose qu'on construit à celui d'artefact qu'on promeut, et pourquoi la production ne rebuild jamais.

## 8. Récapitulatif des notions clés

| Notion | Ce qu'il faut retenir |
|---|---|
| Compose | Décrit une stack dans un fichier, la lance d'une commande |
| Réseau automatique | Compose crée un réseau dédié, le DNS par nom marche d'emblée |
| `build` vs `image` | Construire en développement, consommer une image publiée en production |
| `depends_on` simple | Garantit l'ordre de démarrage, pas la disponibilité |
| `condition: service_healthy` | Attend qu'un service soit prêt, grâce à son healthcheck |
| `.env` | Interpole des valeurs dans le fichier Compose |
| `env_file` | Injecte des variables dans le conteneur. À ne pas confondre |
| `secrets` | Monte un secret en fichier, jamais exposé dans l'inspection |
| `profiles` | Rend des services optionnels, activés à la demande |
| `models` | Déclare un modèle exécuté par Docker, injecté dans un service |
| `down` vs `down -v` | `down` garde les volumes, `down -v` les efface |

## 9. Mise en pratique : la stack complète

Le TP de ce chapitre était intégré à sa lecture, vous avez construit la stack au fil des sections. 
Consolidons et vérifions.

Reprenez le fichier `compose.yaml` de base, celui de la section 3, et lancez-le

```bash
docker compose up -d
docker compose ps
```

Vérifiez que l'API attend bien Qdrant

```bash
docker compose logs api | head -n 20
```

Dans les journaux, l'API ne signale aucune erreur de connexion à Qdrant au démarrage, contrairement à ce qui se passait aux chapitres précédents. 
Elle a attendu, grâce au `condition: service_healthy`, que Qdrant soit prêt avant de démarrer. Le problème d'ordre est réglé.

Indexez, cherchez, et vérifiez que la persistance fonctionne toujours

```bash
curl -s -X POST http://localhost:8000/index | jq
curl -s -X POST http://localhost:8000/search \
  -H "Content-Type: application/json" \
  -d '{"query": "la voiture electrique en ville", "limit": 3}' | jq

docker compose down
docker compose up -d
sleep 15
curl -s -X POST http://localhost:8000/search \
  -H "Content-Type: application/json" \
  -d '{"query": "la voiture electrique en ville", "limit": 3}' | jq
```

Après un down puis un up, la recherche fonctionne sans réindexation. 
Les volumes ont survécu au cycle, exactement comme au chapitre 4, mais cette fois gérés par Compose.

Activez le résumé, dans la variante de votre choix, et testez `/digest`

Avec le modèle local :

```bash
docker compose -f compose.local.yaml --profile digest-local up -d
curl -s -X POST http://localhost:8000/digest \
  -H "Content-Type: application/json" \
  -d '{"query": "la voiture electrique en ville", "limit": 3}' | jq
```

Le résumé est produit par un modèle tournant localement. 
Vous pouvez refaire l'exercice avec `compose.remote.yaml` si vous disposez d'une clé, et constater que ni l'image ni le code ne changent.

Nettoyez

```bash
docker compose down
```

## Points de vérification

À ce stade, vous devez être capable de :

- expliquer pourquoi le DNS par nom fonctionne d'emblée avec Compose alors qu'il fallait créer un réseau à la main au chapitre 3 ;
- distinguer `depends_on` simple de `depends_on` avec `condition: service_healthy`, et dire lequel règle réellement l'ordre de démarrage ;
- expliquer pourquoi un secret ne doit pas passer par une variable d'environnement, et le prouver avec `docker inspect` ;
- dire ce que fait un profile, et pourquoi `/digest` en porte un ;
- expliquer ce qui change et ce qui ne change pas entre la variante locale et la variante distante du modèle ;
- dire ce que deviendrait le service api en production, et ce que cela signifie pour l'image.

## 10. Pour aller plus loin

**Voir le modèle tourner.** Quand la stack locale est active, la commande `docker model ls` liste les modèles connus de Docker, et `docker model ps` montre celui qui tourne.  

>docker model ls
>MODEL NAME  PARAMETERS  QUANTIZATION    ARCHITECTURE  MODEL ID      CREATED        CONTEXT  SIZE        
>smollm2     361.82 M    IQ2_XXS/Q4_K_M  llama         354bf30d0aa3  20 months ago           256.35 MiB  

Vous constaterez que le modèle n'est pas un conteneur ordinaire de votre stack, mais une ressource gérée à part par le moteur d'inférence, que Compose se contente de brancher à votre service.

**Les surcharges de fichiers Compose.** Nous avons écrit trois fichiers Compose distincts, ce qui est pédagogique mais redondant. 
Compose sait fusionner plusieurs fichiers, un fichier de base et des surcharges, avec l'option `-f` répétée.  
En pratique, on écrit un `compose.yaml` commun et des `compose.override.yaml` qui n'ajoutent que les différences, plutôt que de dupliquer. 
C'est un raffinement utile pour un vrai projet.

**Une question pour le chapitre 7.** Vous avez vu que le service api peut utiliser `build: .` ou `image: ghcr.io/....` 

En développement, vous construisez.  

Mais qui construit l'image `ghcr.io/datascientest/sillage-api:1.0.0` que consommerait la production, et qui garantit qu'elle a été testée avant d'arriver là ?
C'est toute l'histoire du prochain chapitre.

## Conclusion

Ce chapitre a rassemblé en un seul fichier tout ce que vous saviez faire séparément. 
Compose décrit une stack de manière déclarative, ses réseaux, ses volumes, ses variables, ses dépendances, et la lance d'une commande.  
Il ne cache aucune magie : il exprime dans un fichier lisible ce que vous tapiez en commandes, et il vous offre en prime le réseau dédié qui fait fonctionner le DNS par nom sans effort, épargnant à ses utilisateurs le piège du chapitre 3.

Vous avez réglé pour de bon le problème d'ordre de démarrage, en distinguant démarrer d'être prêt, et en vous appuyant sur le healthcheck écrit au chapitre 5 pour qu'un service attende qu'un autre soit réellement disponible.  
Vous avez appris à sortir la configuration de l'image avec le `.env`, à traiter un secret comme un secret plutôt que comme une variable exposée, et à rendre des fonctionnalités optionnelles avec les profiles.

Surtout, vous avez fait tourner la même application contre un modèle local et un modèle distant sans jamais reconstruire l'image, ce qui n'est pas un détail technique mais la démonstration à petite échelle du principe qui structure tout ce cours : la configuration sort de l'image, et l'artefact reste figé.  
Vous avez d'ailleurs entrevu la suite, en remplaçant un `build: .` par un `image: ghcr.io/...`, ce simple échange qui sépare le développement, où l'on construit, de la production, où l'on consomme.

C'est précisément cet échange que le chapitre 7 met au centre. 
Nous répondrons à la question restée ouverte : qui construit l'image que consomme la production, qui garantit qu'elle a été testée, et pourquoi cette image ne doit jamais, au grand jamais, être reconstruite au moment du déploiement.  
Vous découvrirez le registre non plus comme un simple entrepôt d'images, mais comme le point de vérité entre ce que vous testez et ce qui tourne réellement, et vous publierez votre propre image sur GitHub Container Registry, à travers une chaîne d'intégration qui la construira, la testera et la scannera avant de la laisser passer.
