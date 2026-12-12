# WordPress e MySQL su Kubernetes

Laboratorio per la challenge L2 di Kiratech. Ho scelto WordPress perché nella mia precedente esperienza lavorativa mi è capitato di occuparmi della sua configurazione e di risolvere alcuni problemi legati al suo funzionamento.
Per la challenge ho voluto approfondire il troubleshooting su Kubernetes, simulando due guasti che rendevano il sito irrangiungibile.

Ho adattato l’esempio Kubernetes di WordPress con volumi persistenti a un cluster k3d locale. Il progetto usa immagini container esistenti, un namespace dedicato, manifest gestiti con Kustomize e un Ingress Traefik.

[Repository originale di WordPress](https://github.com/WordPress/WordPress) · [Tutorial Kubernetes di riferimento](https://kubernetes.io/docs/tutorials/stateful-application/mysql-wordpress-persistent-volume/)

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
Le requests e i limits di cpu e memoria sono stati configurati sulla base dei consumi rilevati tramite `kubectl top pods`, lasciando un margine per eventuali picchi di utilizzo.

## Installazione su Windows

Occorrono Git, Docker Desktop avviato con container Linux, k3d, kubectl e la porta locale `8080` libera. Eseguire i comandi in PowerShell.

**1. Clonare il repository.** Sostituire `URL_DEL_REPOSITORY` con l’URL disponibile nel menu **Code** di GitHub. I comandi successivi partono dalla radice del progetto.

```powershell
git clone URL_DEL_REPOSITORY kiratech-wordpress-lab
cd kiratech-wordpress-lab
```

**2. Creare il cluster.** La configurazione in `k3d/k3d-config.yaml` collega la porta locale `8080` alla porta `80` del load balancer. Attendere che i nodi risultino `Ready` e verificare che Docker mostri `127.0.0.1:8080`.

```powershell
k3d cluster create --config ./k3d/k3d-config.yaml
kubectl --context k3d-kiratech-wp get nodes
docker port k3d-kiratech-wp-serverlb 80/tcp
```

**3. Preparare le credenziali locali.** Alla prima installazione copiare il modello. Nel file risultante sostituire i segnaposto con due password distinte, una per l’utente applicativo e una per root, seguendo il formato del modello. Tenere `k8s/mysql-secret.yaml` escluso da Git tramite `.gitignore`.

```powershell
Copy-Item ./k8s/mysql-secret.example.yaml ./k8s/mysql-secret.yaml
```

**4. Installare l’applicazione.** Kustomize applica le risorse elencate in `k8s/kustomization.yaml`.

```powershell
kubectl --context k3d-kiratech-wp apply -k ./k8s
kubectl -n wordpress rollout status deployment/mysql --timeout=3m
kubectl -n wordpress rollout status deployment/wordpress --timeout=3m
```

**5. Aprire il sito.** Dal browser del PC del lab accedere a [WordPress](http://localhost:8080). Al primo avvio completare l’installazione guidata e creare l’utente amministratore del sito. Le visite successive passano dallo stesso indirizzo tramite Traefik.

## Verifica e demo

1. Controllare che i due pod siano `1/1 Running`, i PVC `Bound` e l’Ingress associato alla classe `traefik`. Gli EndpointSlice mostrano gli indirizzi dei pod associati ai Service.

   ```powershell
   kubectl -n wordpress get pods,svc,ingress,pvc
   kubectl -n wordpress get endpointslices
   ```

2. Dalla bacheca pubblicare un articolo chiamato **Test persistenza Kiratech** e aprirlo nel browser. Per verificare la persistenza, annotare il nome del pod MySQL, riavviare il Deployment e attendere che WordPress torni disponibile. Controllare il nome del nuovo pod e aggiornare l’articolo per rileggere il testo originale.

   ```powershell
   kubectl -n wordpress rollout restart deployment/mysql
   kubectl -n wordpress rollout status deployment/mysql --timeout=3m
   kubectl -n wordpress rollout status deployment/wordpress --timeout=3m
   kubectl -n wordpress get pods
   ```

3. Mostrare i log recenti delle due applicazioni e gli eventi del namespace.

   ```powershell
   kubectl -n wordpress logs deployment/wordpress --tail=30
   kubectl -n wordpress logs deployment/mysql --tail=30
   kubectl -n wordpress get events --sort-by=.metadata.creationTimestamp
   ```

4. Mostrare uno dei guasti provati nel lab. Con MySQL a zero repliche, WordPress risultava `0/1 Running` e la readiness probe restituiva HTTP 500. Con il selector del Service impostato su `app=wordpress-error`, il campo `Endpoints` era vuoto perché il pod aveva la label `app=wordpress`. In entrambi i casi il browser mostrava `no available server`. Le procedure di diagnosi, ripristino ed escalation sono nel [runbook](docs/runbook.md).

## Arresto e rimozione

Per sospendere il lab usare `k3d cluster stop kiratech-wp`. Per riprendere sullo stesso cluster usare `k3d cluster start kiratech-wp`.

Per **eliminare definitivamente** il lab eseguire il comando seguente. La rimozione del cluster con questo storage locale comporta la perdita degli articoli e dei file salvati nei suoi volumi.

```powershell
k3d cluster delete kiratech-wp
```

Per reinstallare, ripetere la creazione del cluster e il deploy usando il Secret locale già compilato. Al primo accesso si apre una nuova installazione WordPress.

## Come riutilizzerei il deploy con Krateo

Per questo ambiente ho utilizzato Kustomize per applicare i manifest di Wordpress e MySQL. Se dovessi preparare lo stesso ambiente per più team, userei Krateo per mettere a disposizione un template interno.
Chi fa richiesta può indicare solo pochi parametri.

| Parametro | Esempio | Utilizzo |
|---|---|---|
| Nome istanza | `blog-demo` | Identificare le risorse della singola installazione |
| Namespace | `team-demo` | Scegliere dove distribuire l’applicazione |
| Host | `blog.demo.example` | Configurare la regola Ingress |
| Secret esistente | `blog-db-credentials` | Collegare le credenziali del database |

Partirei dai manifest del lab per definire quali impostazioni mantenere uguali per tutti i team, come le porte dei Service e i controlli di readiness. A ogni richiesta, Krateo potrebbe usare il template e i parametri inseriti nel portale per creare i Deployment, i Service, l'Ingress e i pvc nel namespace scelto.
[Documentazione Krateo](https://docs.krateo.io/how-to-guides/kco-operations/create-composition/)

## Uso dell’AI e verifiche manuali

Ho utilizzato l'AI come strumento per approfondire le possibili cause delle anomalie riscontrate e migliorare la documentazione tecnica.

Un esempio riguarda la simulazione dell'indisponibilità di MYSQL. Ho utilizzato l'AI per approfondire la relazione tra il fallimento della readiness probe di Wordpress e l'indisponibilità del servizio tramite Ingress.

Ho verificato personalmente quanto suggerito attraverso i comandi kubectl, analizzando lo stato dei pod, gli eventi e il comportamento dell'applicazione prima e dopo il ripristino del database.
