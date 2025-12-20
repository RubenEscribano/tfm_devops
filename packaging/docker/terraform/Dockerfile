# Terraform CLI + utilidades básicas para el pipeline
# Se espera que las credenciales AWS se inyecten en tiempo de ejecución (env/volumen)
ARG TF_VERSION=1.9.5
FROM hashicorp/terraform:${TF_VERSION}

RUN apk add --no-cache bash git openssh curl jq python3 aws-cli-v2 \
    && adduser -D -g '' tfuser

USER tfuser
WORKDIR /workspace

# Ejemplo de uso:
# docker build -t tfm/terraform .
# docker run --rm -it -v $PWD:/workspace tfm/terraform version
