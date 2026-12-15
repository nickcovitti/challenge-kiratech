# WordPress e MySQL su Kubernetes

Laboratorio per la challenge L2 di Kiratech. Ho scelto WordPress perché nella mia precedente esperienza lavorativa mi è capitato di occuparmi della sua configurazione e di risolvere alcuni problemi legati al suo funzionamento.
Per la challenge ho voluto approfondire il troubleshooting su Kubernetes, simulando due guasti che rendevano il sito irraggiungibile.

Ho adattato l’esempio Kubernetes di WordPress con volumi persistenti a un cluster k3d locale. Il progetto usa immagini container esistenti, un namespace dedicato, manifest gestiti con Kustomize e un Ingress Traefik.

[Repository originale di WordPress](https://github.com/WordPress/WordPress) · [Tutorial Kubernetes di riferimento](https://kubernetes.io/docs/tutorials/stateful-application/mysql-wordpress-persistent-volume/)

**Per provare il sito** segui [Installazione su Windows](#installazione-su-windows). Il laboratorio funziona anche senza Jenkins. Per la demo dei guasti consulta il [runbook](docs/runbook.md). Per automatizzare la verifica e il rilascio usa la [guida Jenkins](docs/jenkins.md).

## Architettura

```mermaid
flowchart TD
    browser[Browser sul PC del lab] -->|localhost:8080| lb[Load balancer k3d]
    lb -->|HTTP| ingress[Traefik con regola Ingress WordPress]
    ingress -->|backend porta 80| svc[Service wordpress]
    svc --> wp[Pod WordPress]
    wp -->|file e upload| files[Volume WordPress]
    wp -->|TCP 3306| dbsvc[Service mysql]
    dbsvc --> db[Pod MySQL]
    db -->|articoli e configurazioni| data[Volume MySQL]
```

Nel namespace `wordpress` ogni componente ha un Deployment, un Service e un PVC. WordPress si collega al database usando il nome del Service `mysql`, che rimane valido anche quando cambia l’IP del pod. Le credenziali provengono dal Secret `mysql-credentials`. Il lab usa una replica per componente e la StorageClass `local-path`: la prova di persistenza riguarda la ricreazione del pod sullo stesso cluster.
Le requests e i limits di CPU e memoria sono stati configurati sulla base dei consumi rilevati tramite `kubectl top pods`, lasciando un margine per eventuali picchi di utilizzo.

| Componente | Configurazione del laboratorio | Controllo di disponibilità |
|---|---|---|
| MySQL | `mysql:8.4`, PVC `mysql-data` da 1 GiB | Connessione TCP sulla porta 3306 |
| WordPress | `wordpress:7.1.5-php8.2-apache`, PVC `wordpress-data` da 1 GiB | Richiesta HTTP a `/wp-login.php` |
| k3d | Un server, nessun agent aggiuntivo | Nodo `Ready` e Ingress Traefik raggiungibile |

Entrambi i Deployment usano `Recreate`. Durante la sostituzione di un pod il sito può essere temporaneamente indisponibile. I volumi locali conservano i dati tra riavvii sullo stesso nodo. Per recuperare i dati dopo la perdita del cluster serve un backup separato.

## Installazione su Windows

Occorrono Git, Docker Desktop avviato con container Linux, k3d, kubectl e la porta locale `8080` libera. Eseguire i comandi in PowerShell.

**1. Clonare il repository.**

```powershell
git clone --branch feature/jenkins-pipeline https://github.com/nickcovitti/challenge-kiratech
cd challenge-kiratech
```

Lo ZIP contiene la versione del branch `feature/jenkins-pipeline`. Se lo hai già estratto, apri PowerShell nella cartella che contiene `Jenkinsfile` e salta il clone. Se il branch è già confluito nel ramo predefinito ed è stato rimosso, ometti `--branch feature/jenkins-pipeline`.

**2. Creare il cluster.** La configurazione in `k3d/k3d-config.yaml` collega la porta locale `8080` alla porta `80` del load balancer. Attendere che i nodi risultino `Ready` e verificare che Docker mostri `127.0.0.1:8080`.

```powershell
k3d cluster create --config ./k3d/k3d-config.yaml
kubectl --context k3d-kiratech-wp get nodes
docker port k3d-kiratech-wp-serverlb 80/tcp
```

**3. Preparare le credenziali locali.** Alla prima installazione copiare il modello. Nel file risultante sostituire i segnaposto con due password distinte, una per l’utente applicativo e una per root, seguendo il formato del modello. Tenere `k8s/mysql-secret.yaml` escluso da Git tramite `.gitignore`.

```powershell
if (!(Test-Path ./k8s/mysql-secret.yaml)) {
    Copy-Item ./k8s/mysql-secret.example.yaml ./k8s/mysql-secret.yaml
}
notepad ./k8s/mysql-secret.yaml
```

Compilare entrambi i campi sotto `stringData`, `MYSQL_PASSWORD` e `MYSQL_ROOT_PASSWORD`, con valori testuali tra virgolette. Verificare che siano distinti e non vuoti. Per un volume MySQL già inizializzato usare le password esistenti. La modifica del solo Secret non aggiorna le password nel database.

**4. Installare l’applicazione.** Kustomize applica le risorse elencate in `k8s/kustomization.yaml`.

```powershell
kubectl --context k3d-kiratech-wp apply -k ./k8s
kubectl --context k3d-kiratech-wp -n wordpress rollout status deployment/mysql --timeout=3m
kubectl --context k3d-kiratech-wp -n wordpress rollout status deployment/wordpress --timeout=3m
```

**5. Aprire il sito.** Dal browser del PC del lab accedere a [WordPress](http://localhost:8080). Al primo avvio completare l’installazione guidata e creare l’utente amministratore del sito. Le visite successive passano dallo stesso indirizzo tramite Traefik.

## Deploy manuale con Jenkins (opzionale)

Ho aggiunto una pipeline per ripetere i controlli e applicare gli aggiornamenti dopo la prima installazione. Il job legge il [Jenkinsfile](Jenkinsfile) da GitHub e parte su richiesta.

| Percorso | Quando si usa | Risorse |
|---|---|---|
| [k8s/](k8s/kustomization.yaml) | Prima installazione da PowerShell | Namespace, Secret locale e le sette risorse applicative |
| [k8s/rbac/](k8s/rbac/kustomization.yaml) | Preparazione dell’accesso Jenkins | ServiceAccount, Role e RoleBinding |
| [k8s/base/](k8s/base/kustomization.yaml) | Aggiornamento da Jenkins | Due Deployment, due Service, due PVC e un Ingress |

Con **DEPLOY** deselezionato Jenkins verifica i manifest e simula l’applicazione sul server. Selezionandolo, applica le risorse, attende entrambi i rollout e verifica che la pagina di login risponda con HTTP 200. La [guida Jenkins](docs/jenkins.md) descrive configurazione, rinnovo delle credenziali e diagnosi.

## Verifica e demo

1. Controllare che i due pod siano `1/1 Running`, i PVC `Bound` e l’Ingress associato alla classe `traefik`. Gli EndpointSlice mostrano gli indirizzi dei pod associati ai Service.

   ```powershell
   kubectl --context k3d-kiratech-wp -n wordpress get pods,svc,ingress,pvc
   kubectl --context k3d-kiratech-wp -n wordpress get endpointslices
   ```

2. Dalla bacheca pubblicare un articolo chiamato **Test persistenza Kiratech** e aprirlo nel browser. Per verificare la persistenza, annotare il nome del pod MySQL, riavviare il Deployment e attendere che WordPress torni disponibile. Controllare il nome del nuovo pod e aggiornare l’articolo per rileggere il testo originale.

   ```powershell
   kubectl --context k3d-kiratech-wp -n wordpress rollout restart deployment/mysql
   kubectl --context k3d-kiratech-wp -n wordpress rollout status deployment/mysql --timeout=3m
   kubectl --context k3d-kiratech-wp -n wordpress rollout status deployment/wordpress --timeout=3m
   kubectl --context k3d-kiratech-wp -n wordpress get pods
   ```

3. Mostrare i log recenti delle due applicazioni e gli eventi del namespace.

   ```powershell
   kubectl --context k3d-kiratech-wp -n wordpress logs deployment/wordpress --tail=30
   kubectl --context k3d-kiratech-wp -n wordpress logs deployment/mysql --tail=30
   kubectl --context k3d-kiratech-wp -n wordpress get events --sort-by=.metadata.creationTimestamp
   ```

4. Mostrare uno dei guasti provati nel lab. Con MySQL a zero repliche, WordPress risultava `0/1 Running` e la readiness probe restituiva HTTP 500. Con il selector del Service impostato su `app=wordpress-error`, il campo `Endpoints` era vuoto perché il pod aveva la label `app=wordpress`. In entrambi i casi il browser mostrava `no available server`. Le procedure di diagnosi, ripristino ed escalation sono nel [runbook](docs/runbook.md).

## Arresto e rimozione

Per sospendere il lab usare `k3d cluster stop kiratech-wp`. Per riprendere sullo stesso cluster usare `k3d cluster start kiratech-wp`.

Se hai configurato Jenkins, prima di eliminare il cluster scollega il container dalla rete con `docker compose -f ./jenkins/docker-compose.yaml down`. Il volume Jenkins rimane disponibile. Dopo la ricreazione del cluster ripeti la configurazione RBAC e genera un nuovo kubeconfig.

Per **eliminare definitivamente** il lab eseguire il comando seguente. La rimozione del cluster con questo storage locale comporta la perdita degli articoli e dei file salvati nei suoi volumi.

```powershell
k3d cluster delete kiratech-wp
```

Per reinstallare, ripetere la creazione del cluster e il deploy usando il Secret locale già compilato. Al primo accesso si apre una nuova installazione WordPress.

## Come riutilizzerei il deploy con Krateo

Per questo ambiente ho utilizzato Kustomize per applicare i manifest di WordPress e MySQL. Se dovessi preparare lo stesso ambiente per più team, userei Krateo per mettere a disposizione un template interno.
Chi fa richiesta può indicare solo pochi parametri.

| Parametro | Esempio | Utilizzo |
|---|---|---|
| Nome istanza | `blog-demo` | Identificare le risorse della singola installazione |
| Namespace | `team-demo` | Scegliere dove distribuire l’applicazione |
| Host | `blog.demo.example` | Configurare la regola Ingress |
| Secret esistente | `blog-db-credentials` | Collegare le credenziali del database |

Partirei dai manifest del lab per definire quali impostazioni mantenere uguali per tutti i team, come le porte dei Service e i controlli di readiness. A ogni richiesta, Krateo potrebbe usare il template e i parametri inseriti nel portale per creare i Deployment, i Service, l'Ingress e i PVC nel namespace scelto.
[Documentazione Krateo](https://docs.krateo.io/how-to-guides/kco-operations/create-composition/)

## Uso dell’AI e verifiche manuali

Ho usato l’AI per analizzare i guasti, preparare la pipeline Jenkins e lo script Bash e rivedere la documentazione. Ho eseguito il dry run, il deploy e il controllo HTTP sul cluster locale.

Un esempio riguarda la simulazione dell'indisponibilità di MySQL. Ho utilizzato l'AI per approfondire la relazione tra il fallimento della readiness probe di WordPress e l'indisponibilità del servizio tramite Ingress.

Ho verificato personalmente quanto suggerito attraverso i comandi kubectl, analizzando lo stato dei pod, gli eventi e il comportamento dell'applicazione prima e dopo il ripristino del database.
