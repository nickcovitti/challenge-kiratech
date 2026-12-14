pipeline {
    agent any

    options {
        disableConcurrentBuilds()
        timeout(time: 10, unit: 'MINUTES')
    }

    parameters {
        booleanParam(
            name: 'DEPLOY',
            defaultValue: false,
            description: 'Esegui il deploy sul cluster Kubernetes'
        )
    }

    environment {
        NAMESPACE = 'wordpress'
        KUSTOMIZE_PATH = 'k8s/base'
        KUBECONFIG_ID = 'kubeconfig-kiratech-test'
        WORDPRESS_HOST = 'localhost:8080'
        HEALTH_CHECK_PATH = '/wp-login.php'
    }

    stages {

        stage('Validate Kustomize') {
            steps {
                sh '''
                    kubectl kustomize "$KUSTOMIZE_PATH" > /dev/null
                '''
            }
        }

        stage('Dry Run') {
            steps {
                withCredentials([
                    file(
                        credentialsId: env.KUBECONFIG_ID,
                        variable: 'KUBECONFIG'
                    )
                ]) {
                    sh '''
                        kubectl apply -k "$KUSTOMIZE_PATH" \
                            -n "$NAMESPACE" \
                            --dry-run=server
                    '''
                }
            }
        }

        stage('Deploy Kubernetes') {
            when {
                expression { params.DEPLOY }
            }
            steps {
                withCredentials([
                    file(
                        credentialsId: env.KUBECONFIG_ID,
                        variable: 'KUBECONFIG'
                    )
                ]) {
                    sh '''
                        kubectl apply -k "$KUSTOMIZE_PATH" \
                            -n "$NAMESPACE"
                    '''
                }
            }
        }

        stage('Verify Rollout') {
            when {
                expression { params.DEPLOY }
            }
            steps {
                withCredentials([
                    file(
                        credentialsId: env.KUBECONFIG_ID,
                        variable: 'KUBECONFIG'
                    )
                ]) {
                    sh '''
                        kubectl rollout status deployment/mysql \
                            -n "$NAMESPACE" --timeout=180s

                        kubectl rollout status deployment/wordpress \
                            -n "$NAMESPACE" --timeout=180s

                        kubectl get pods -n "$NAMESPACE"
                    '''
                }
            }
        }

        stage('Health Check') {
            when {
                expression { params.DEPLOY }
            }

            steps {
                withCredentials([
                    file(
                        credentialsId: env.KUBECONFIG_ID,
                        variable: 'KUBECONFIG'
                    )
                ]) {
                    sh '''
                        API_SERVER=$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')

                        LB_HOST=$(echo "$API_SERVER" | cut -d '/' -f 3 | cut -d ':' -f 1)

                        HEALTH_URL="http://${LB_HOST}${HEALTH_CHECK_PATH}"

                        echo "Health Check URL: $HEALTH_URL"

                        for i in 1 2 3 4 5; do

                            echo "Tentativo $i/5"

                            HTTP_CODE=$(curl -sS \
                                --connect-timeout 5 \
                                --max-time 10 \
                                -o /dev/null \
                                -w "%{http_code}" \
                                -H "Host: $WORDPRESS_HOST" \
                                "$HEALTH_URL") || HTTP_CODE="000"

                            echo "HTTP Status: $HTTP_CODE"

                            if [ "$HTTP_CODE" = "200" ]; then
                                echo "WordPress raggiungibile correttamente"
                                exit 0
                            fi

                            if [ "$i" -lt 5 ]; then
                                sleep 10
                            fi

                        done    

                        echo "Health Check fallito"
                        exit 1
                    '''
                }
            }
        }                                                                                                                                                                                                       
                                                                                                       
    }

    post {
        success {
            echo 'Pipeline completata con successo'
        }

        failure {
            echo 'Pipeline fallita'
        }
    }
}