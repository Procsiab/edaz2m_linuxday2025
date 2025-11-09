podman run --rm -it --name emqx \
    -p 1883:1883 -p 8083:8083 -p 8084:8084 -p 8883:8883 -p 18083:18083 \
    -e EMQX_NODE__NAME='emqx@localhost' \
    -v $PWD/volume_emqx/data:/opt/emqx/data:Z -v $PWD/volume_emqx/log:/opt/emqx/log:Z \
    emqx/emqx-enterprise:6.0.0
