# Event-Driven Ansible via MQTT for home automation

## Introduction

This project allows to set up a proof of concept home automation engine for MQTT driven devices, through Ansible's playbooks and rulebooks.

The specific use case that is referenced implements a light bulb toggling based on the detection of a movement sensor.

The tools used are:
- **Zigbee2MQTT**, not included in this project and assumed to be up and running (optional to run a demonstration)
- **EMQX server**, an enterprise grade MQTT broker that allows ampng the other things to trigger webhooks on topic publish
- **EDA server**, the automation engine that will run a playbook when triggered by a webhook from EMQX

I did test the environment by running all the components through Podman and podman-compose, so I will assume that is what is used to reproduce this setup.

## Preparation

### Running the EMQX container

I suggest creating in advance the folders for the container volumes persistence, for example with the command:

```bash
mkdir -p volume_emqx/data volume_emqx/log
```

Assuming that you are OK with the node name `emqx@localhost` for the broker, just run the following command:

```bash
podman run --rm -it --name emqx \
    -p 1883:1883 -p 8083:8083 -p 8084:8084 -p 8883:8883 -p 18083:18083 \
    -e EMQX_NODE__NAME='emqx@localhost' \
    -v $PWD/volume_emqx/data:/opt/emqx/data:Z -v $PWD/volume_emqx/log:/opt/emqx/log:Z \
    emqx/emqx-enterprise:6.0.0
```

After the EMQX container has fully started, you can access its web interface at `http://localhost:18083/`, by using the user name *admin* and the password *public* (you may change the credentials inside the user settoings).

### Running the EDA server container

Clone the repository, change to the compose folder and checkout the tested tag:

```bash
git clone https://github.com/ansible/eda-server.git
cd eda-server/tools/docker
git checkout 2024.3.4
```

Add the following environment variable lines to the `docker-compose-stage.yaml` file in the current directory (you can add them safely under line number ):

```
  - EDA_WEBHOOK_HOST=${EDA_WEBHOOK_HOST:-eda-api:8001}
  - EDA_WEBHOOK_SERVER=http://${EDA_WEBHOOK_HOST:-eda-api:8001}
  - EDA_ALLOW_LOCAL_RESOURCE_MANAGEMENT=${EDA_ALLOW_LOCAL_RESOURCE_MANAGEMENT:-True}
  - EDA_ALLOW_LOCAL_ASSIGNING_JWT_ROLES=${EDA_ALLOW_LOCAL_ASSIGNING_JWT_ROLES:-True}
  - EDA_RESOURCE_SERVER__SECRET_KEY='replacemewithsecret'
```

Outside a demo environment you shall replace the `EDA_RESOURCE_SERVER__SECRET_KEY` with a secret random value.

Run the components with the following command:

```bash
podman-compose -f docker-compose-stage.yaml up
```

The web UI can be reached at `https://localhost:8443`, with the API documentation at `/api/eda/v1/docs`. The default credentials right at the first start are user name *admin* with password *testpass*.

### Build the EDA decision environment container

Event-Driven Ansible requires to run the rulebooks inside a so-called decision environment, a specialized Linux container which bundles the dependencies required to run the playbooks triggered from the events.

To build this project's decision environment as declared by the file `build_decision-env-ld2025.yml` you may run the following command:

```bash
ansible-builder build -f build_decision-env-ld2025.yml -t procsiab/linuxday2025-decision-env:latest
```

You may run the decision environment directly outside of EDA server for debugging purposes, with the following command:

```bash
podman run -it --rm -v ./ansible:/app/ansible:Z -p 5000:8000 --name decision-env -u appuser procsiab/linuxday2025-decision-env:0.0.6 bash
```

From inside the "stand alone" decision environment container, you can run the demo rulebook with the following command:

```bash
ansible-rulebook -r ansible/rulebooks/rule_movement_lights_hallway.yml -v
```

## Configuration

### Connect Zigbee2MQTT to the EMQX broker

I will achieve the connection between EMQX broker and the Zigbee2MQTT tool by creating a dedicated service user on EMQX:

- Expand the left side menu and navigate to Access Control > Authentication
- Click on Create in the top right corner
- Choose Password-Based, Next, Built-In Database, Next, leave the defaults and click Create.
- Click Users on the Action column of the new Built-In Database row, and add the user *dominus* with password *exmachina*.
- Inside Zigbee2MQTT navigate to Settings > Settings > MQTT and set accordingly the fields "password" and "username".

### Set a webhook in EMQX on a topic

When Zigbee2MQTT publishes the movement sensor data update inside the topic `zigbee2mqtt/ikea_hall_movement` we shall notify the EDA server passing the MQTT message's payload to it.

I will achieve this by setting up an HTTP webhook on the mentioned topic, inside EMQX:

- Expand the left side menu and navigate to Integration > Webhooks
- Click Create in the top right corner
- Set the name as `hall_movement`
- Choose the only trigger as "Message Publish"
- Click the filter button and compile the topic name `zigbee2mqtt/ikea_hall_movement` inside the adjacent text box
- Select POST as method
- Compile the URL as `http://host.containers.internal:5000` (we will ask the Ansible rulebook to listen on that port for webhooks)
- Click save

### Prepare the rulebook activation inside EDA server

For running a rulebook inside EDA server we need to provide a decision environment image to download from a container registry; from the EDA web interface:

- Expand the left side menu and navigate to Decision Environments
- Click Create decision environment at the top
- Choose a reasonable and unique name and description, and the Default organization
- Provide the URI for your decision environment, or for replicating my same demo compile the Image text box with `docker.io/procsiab/linuxday2025-decision-env:0.0.6`

To run a playbook inside a decision environment you are required to provide access to a Git version control system: I used a local Forgejo server by creating a read only API access token inside it and adding it inside EDA server as a Credential (from the Access Management in the left side menu).

After a credential with correct permission is issued from the Git server and imported into EDA server, I added the connection to a Git repository holding the playbook by creating a Project and providing the same Credential ID inside the Project settings

Finally, I added a Rulebook Activation from the left side menu:

- Navigate to Rulebook Activations and click Create rulebook activation at the top
- Select Default Organization, the Project and Decision Environment created before, and inside the project select the correct rulebook (detected from the Git repository, should end with `.yaml` or `.yml`)
- Enable the switch for the Rulebook Activation enabled
- Click Create rulebook activation at the bottom left

## Run the demonstration

At this point, triggering a movement sensor called `ikea_hall_movement` inside Zigbee2MQTT or directly sending a JSON payload that contains at least `{"occupancy":true}` on the topic `zigbee2mqtt/ikea_hall_movement` will trigger the rulebook `rule_movement_lights_hallway.yml` that in turn would run the playbook `play_movement_lights_hallway.yml` which will publish via MQTT a message to toggle the state of a light called `sonoff_hall_ceiling` according to the occupancy state detected by the sensor.

---

## External resources

Ansible Galaxy Collection with EDA plugins necessary for rulebook execution:

https://galaxy.ansible.com/ui/repo/published/ansible/eda/

Connect the webhook to a local EDA server instance:

https://forum.ansible.com/t/eda-webook-endpoint/5747/6

Feature absent for supporting inventory in action `run_playbook` inside EDA server:

https://github.com/ansible/eda-server/issues/1197
