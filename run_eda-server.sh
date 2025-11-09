pushd eda-server/tools/docker
podman-compose -f docker-compose-stage.yaml up
podman-compose -f docker-compose-stage.yaml down -v
podman volume prune -f
popd
