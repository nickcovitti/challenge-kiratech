# Runbook operativo - WordPress e MySQL su Kubernetes

## 1. Informazioni sull'ambiente

| Componente | Configurazione |
|---|---|
| Cluster | kiratech-wp |
| Kubernetes | K3s tramite k3d |
| Context | k3d-kiratech-wp |
| Namespace | wordpress |
| Applicazione | WordPress |
| Database | MySQL |
| Ingress Controller | Traefik |
| StorageClass | local-path |
| Gestione manifest | Kustomize |
| URL Applicazione | http://localhost:8080 |

## 2. Verifiche preliminari

In caso di segnalazione di disservizio, verificare lo stato generale dell'ambiente.

### Verifica dello stato dei nodi

```bash
kubectl --context k3d-kiratech-wp get nodes
```

Verificando che tutti i nodi risultino in stato 'Ready'.

### Verifica delle risorse applicative

```bash
kubectl -n wordpress get deployments,pods,svc,ingress,pvc
```

In condizioni di normale funzionamento:

- I deployment devono avere tutte le repliche disponibili.
- I pod devono risultare '1/1 Running'.
- I PersistentVolumeClaim devono risultare 'Bound'.
- I Service e l'Ingress devono essere presenti.

### Verifica degli eventi

```bash
kubectl -n wordpress get events
```

Analizzare eventuali eventi di tipo Warning, verificandone il messaggio, la frequenza e l'ultima occorenza.

---

## 3. Scenario 1 - Indisponibilità del database MySQL

### 3.1 Descrizione

Wordpress dipende dal database MySQL per la gestione dei contenuti e delle configurazioni applicative.

L'indisponibilità del database può compromettere il funzionamento dell'intera applicazione. 

### 3.2 Simulazione del guasto

Nel laboratorio il guasto è stato simulato portando a zero le repliche del deployment MySQL.

```bash
kubectl -n wordpress scale deployment/mysql --replicas=0
```

### 3.3 Sintomi riscontrati

Durante la simulazione sono stati osservati i seguenti sintomi:

- Sito Wordpress non raggiungibile con messaggio 'no available server' sul browser.
- Pod Wordpress in stato '0/1 Running'.
- Assenza del pod MySQL.
- Fallimento della readiness probe di Wordpress con HTTP 500.

### 3.4 Diagnosi

#### Step 1 - Verifica dei deployment e dei pod

```bash
kubectl -n wordpress get deployments,pods
```

Verificare il numero di repliche desiderate e disponibili del deployment e lo stato del pod wordpress.

#### Step 2 - Analisi degli eventi del pod Wordpress

```bash
kubectl -n wordpress describe pod wordpress 
```

Durante la simulazione è stato riscontrato il seguente evento:

```text
Readiness probe failed: HTTP probe failed with statuscode: 500
```

Il fallimento della readiness probe indica che l'applicazione non è pronta a ricevere traffico.

#### Step 3 - Verifica del Service MySQL

```bash
kubectl -n wordpress describe service mysql
```

Verificare la presenza degli endpoint associati al Service.

In assenza di pod pod MySQL disponibili, il Service non dispone di destinazioni pronte per le connessioni.

#### Step 4 - Analisi dei log applicativi

```bash
kubectl -n wordpress logs deployment/wordpress --tail=100
```

Ricercare eventuali errori relativi alla connessione al database.

### 3.5 Causa e Risoluzione

Con MySQL a zero repliche, Wordpress non riusciva a collegarsi al database. Il controllo readiness di Wordpress falliva con 500, quindi Traefik non aveva un pod pronto a cui inviare le richieste.

Dopo aver verificato che il numero di repliche previsto
dalla configurazione sia pari a uno, ripristinare
il Deployment MySQL.

```bash
kubectl -n wordpress scale deployment/mysql --replicas=1
```

```bash
kubectl -n wordpress rollout status deployment/mysql --timeout=3m
```

### 3.6 Verifica del ripristino

```bash
kubectl -n wordpress get pods
```

Verificare che:

- Entrambi i pod risultino 1/1 Running.
- Il Service MySQL presenti un endpoint disponibile.
- WordPress sia raggiungibile tramite browser.
- I contenuti precedentemente pubblicati siano consultabili.

Durante il test è stata verificata la disponibilità
dell'articolo "Test persistenza Kiratech" dopo il ripristino.

### 3.7 Escalation

Effettuare escalation al team di gestione della piattaforma
Kubernetes o al team Database qualora:

- MySQL non torni disponibile dopo il ripristino.
- Il pod MySQL presenti errori di avvio persistenti.
- Si riscontrino problemi di montaggio del volume.
- Si sospetti una perdita o corruzione dei dati.

Allegare alla segnalazione lo stato delle risorse,
gli eventi e i log pertinenti, omettendo eventuali
informazioni sensibili.

---

## 4. Scenario 2 - Selector errato del Service WordPress

### 4.1 Descrizione

Il Service WordPress utilizza un selector per individuare
i pod ai quali inoltrare il traffico HTTP.

Una configurazione errata del selector può rendere
l'applicazione irraggiungibile anche in presenza
di pod funzionanti.


### 4.2 Simulazione del guasto

Il guasto è stato simulato modificando temporaneamente
il selector nel file k8s/wordpress-service.yaml.

Configurazione originale:

```yaml
selector:
  app: wordpress
```

Configurazione errata:

```yaml
selector:
  app: wordpress-error
```

Applicazione della configurazione dalla radice del repository:

```bash
kubectl --context k3d-kiratech-wp apply -k ./k8s
```

### 4.3 Sintomi riscontrati

- Sito WordPress non raggiungibile tramite Ingress
- Messaggio no available server sul browser.
- Campo Endpoints del Service WordPress vuoto.
- Mancata corrispondenza tra selector e label del pod.

### 4.4 Diagnosi

#### Step 1 - Verifica dello stato dei pod e delle label

```bash
kubectl -n wordpress get pods -o wide --show-labels
```

Verificare lo stato dei pod e le label associate
al pod WordPress.

#### Step 2 - Verifica del Service WordPress

```bash
kubectl -n wordpress describe service wordpress
```

Controllare i campi Selector ed Endpoints.

Durante la simulazione è stata rilevata
la seguente configurazione:

| Proprietà | Valore |
|---|---|
| Label del pod | app=wordpress |
| Selector del Service | app=wordpress-error |
| Endpoints | Vuoto |

#### Step 3 - Verifica degli EndpointSlice

```bash
kubectl -n wordpress get endpointslices -l kubernetes.io/service-name=wordpress
```

Verificare se il Service dispone di indirizzi IP
associati ai pod WordPress.

### 4.5 Causa e Risoluzione

Il selector configurato nel Service WordPress
non corrispondeva alla label del pod.

Di conseguenza, Kubernetes non ha individuato
alcun pod corrispondente e il Service è rimasto
privo di endpoint utilizzabili.

Correggere il selector nel file
k8s/wordpress-service.yaml.

```yaml
selector:
  app: wordpress
```

Applicare nuovamente la configurazione tramite Kustomize.

```bash
kubectl --context k3d-kiratech-wp apply -k ./k8s
```

### 4.6 Verifica del ripristino

```bash
kubectl -n wordpress describe service wordpress
```

Verificare che:

- Il selector corrisponda alla label del pod.
- Il campo Endpoints contenga l'IP del pod e la porta 80.
- WordPress sia nuovamente raggiungibile tramite browser.

Gli indirizzi IP dei pod possono variare in seguito
alla loro ricreazione.

### 4.7 Escalation

Effettuare escalation al team di gestione della piattaforma
Kubernetes qualora:

- Gli endpoint rimangano vuoti nonostante la corrispondenza
  tra selector e label e la disponibilità dei pod.
- Si verifichino errori persistenti durante
  l'aggiornamento degli EndpointSlice.
- Il servizio rimanga irraggiungibile dopo la correzione.

Allegare alla segnalazione la configurazione del Service,
le label dei pod, lo stato degli EndpointSlice
e gli eventi rilevanti.

### 4.8 Osservazioni aggiuntive

Durante la simulazione è stato osservato un evento
di tipo Warning:

```text
FailedToUpdateEndpointSlices - Unauthorized
```

Il servizio è tornato operativo dopo la correzione
del selector.

La causa del warning di autenticazione richiede
una verifica separata. In caso di ulteriori occorrenze,
è opportuno coinvolgere il team di gestione
della piattaforma Kubernetes.
