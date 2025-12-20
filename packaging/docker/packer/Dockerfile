# Packer CLI + utilidades básicas para el pipeline
# Credenciales AWS solo en ejecución (env/volumen); no se hornean en la imagen.
ARG PACKER_VERSION=1.11.2
FROM hashicorp/packer:${PACKER_VERSION}

RUN apk add --no-cache bash git openssh curl jq python3 aws-cli-v2 \
    && adduser -D -g '' packeruser

USER packeruser
WORKDIR /workspace

# Ejemplo de uso:
# docker build -t tfm/packer .
# docker run --rm -it -v $PWD:/workspace tfm/packer version
