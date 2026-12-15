FROM jenkins/jenkins:lts-jdk21

USER root

ARG KUBECTL_VERSION=v1.35.5

RUN curl -fsSLo /tmp/kubectl \
    https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl \
    && curl -fsSLo /tmp/kubectl.sha256 \
    https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl.sha256 \
    && echo "$(cat /tmp/kubectl.sha256) /tmp/kubectl" | sha256sum --check \
    && install -m 0755 /tmp/kubectl /usr/local/bin/kubectl \
    && rm /tmp/kubectl /tmp/kubectl.sha256

USER jenkins