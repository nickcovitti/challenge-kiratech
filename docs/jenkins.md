# Deploy di WordPress con Jenkins

Ho aggiunto Jenkins per poter verificare le modifiche ai manifest prima di applicarle al cluster. L'avvio è manuale e la prima installazione di WordPress resta quella descritta nel [README](../README.md).

## Avvio

Con il cluster `kiratech-wp` acceso, esegui questi comandi in PowerShell dalla radice del repository.

```powershell
docker compose -f ./jenkins/docker-compose.yaml up -d --build
docker exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
```

Al primo accesso a [Jenkins](http://localhost:8081), usa la password del secondo comando, installa i plugin suggeriti e crea l'utente amministratore.

## Accesso al cluster

Ho collegato il container Jenkins alla rete Docker di k3d per raggiungere il cluster tramite `k3d-kiratech-wp-serverlb`. Per il deploy uso il ServiceAccount `jenkins` nel namespace `wordpress`.

```powershell
kubectl --context k3d-kiratech-wp apply -k ./k8s/rbac
& "C:\Program Files\Git\bin\bash.exe" ./jenkins/generate-kubeconfig.sh
```

Da **Manage Jenkins → Credentials → System → Global credentials**, aggiungi il file generato come **Secret file** con ID `kubeconfig-kiratech`. Lo script stampa il percorso del file. Contiene il token, quindi tienilo fuori da Git.

## Configurazione del job

Da **New Item** crea una **Pipeline** chiamata `deploy-kiratech-wordpress`. Scegli **Pipeline script from SCM** e imposta Git con questi valori.

| Campo | Valore usato nel laboratorio |
|---|---|
| Repository URL | `https://github.com/nickcovitti/challenge-kiratech.git` |
| Branch Specifier | `*/feature/jenkins-pipeline` |
| Script Path | `Jenkinsfile` |

Lascia disattivati i trigger. Jenkins legge il [Jenkinsfile](../Jenkinsfile) dal branch remoto, quindi prima di provare una modifica ricordati di fare il push.

## Verifica e deploy

Alla prima esecuzione premi **Build Now**. Con `DEPLOY` disattivato, Jenkins genera i manifest da `k8s/base` e fa un dry run sul cluster. Namespace e Secret MySQL restano fuori dalla pipeline.

Per applicare le modifiche, scegli **Build with Parameters** e spunta **DEPLOY**. Jenkins attende il rollout di MySQL e WordPress, poi verifica che `/wp-login.php` risponda con HTTP 200. Se la build fallisce, parti dallo stage in errore e consulta il [runbook](runbook.md#diagnosi-della-pipeline).

<a id="6-rinnovare-la-credenziale"></a>

## Rinnovo del token

Lo script richiede un token di 180 giorni. La durata effettiva dipende dal cluster. Prima della scadenza, riesegui lo script e sostituisci il file con **Update** mantenendo lo stesso ID. Verifica l'accesso con un dry run e rimuovi la copia temporanea del kubeconfig.
