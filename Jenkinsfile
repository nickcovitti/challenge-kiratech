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
                        credentialsId: 'kubeconfig-kiratech-test',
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
                        credentialsId: 'kubeconfig-kiratech-test',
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
                        credentialsId: 'kubeconfig-kiratech-test',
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