#!/bin/bash
# ==============================================================================
# CampusFlow -- Kafka topic bootstrap (runs as one-shot "kafka-init" container)
#
# 1. Waits for the KRaft broker.
# 2. Creates topic campusflow.canteen.transactions (idempotent, 3 partitions).
# 3. Optionally seeds the EMPTY topic with sample canteen events (JSON lines) so the
#    Airflow "consume_streaming_events" task has real streaming data on a fresh
#    install. Seeding is skipped as soon as the topic contains any message.
# Uses only the CLI tools shipped in confluentinc/cp-kafka.
# ==============================================================================
set -euo pipefail

BOOTSTRAP="${KAFKA_BOOTSTRAP_SERVER:-kafka:29092}"
TOPIC="${KAFKA_TOPIC_TRANSACTIONS:-campusflow.canteen.transactions}"
PARTITIONS="${KAFKA_TOPIC_PARTITIONS:-3}"
SEED_ON_INIT="${KAFKA_SEED_ON_INIT:-true}"
SEED_FILE="${KAFKA_SEED_FILE:-/opt/campusflow/kafka/seed/kafka_seed_events.jsonl}"

log() { echo "[kafka-init] $*"; }

log "Waiting for Kafka broker at ${BOOTSTRAP} ..."
for attempt in $(seq 1 60); do
    if kafka-topics --bootstrap-server "${BOOTSTRAP}" --list >/dev/null 2>&1; then
        break
    fi
    if [ "${attempt}" -eq 60 ]; then
        log "ERROR: Kafka broker not reachable after 180s."
        exit 1
    fi
    sleep 3
done
log "Broker is reachable."

kafka-topics --bootstrap-server "${BOOTSTRAP}" --create --if-not-exists \
    --topic "${TOPIC}" --partitions "${PARTITIONS}" --replication-factor 1
kafka-topics --bootstrap-server "${BOOTSTRAP}" --describe --topic "${TOPIC}"

if [ "${SEED_ON_INIT}" != "true" ]; then
    log "Seeding disabled (KAFKA_SEED_ON_INIT=${SEED_ON_INIT})."
    exit 0
fi
if [ ! -s "${SEED_FILE}" ]; then
    log "Seed file ${SEED_FILE} not found - skipping seeding."
    exit 0
fi

# Is the topic empty? Read at most one record from the beginning with a fresh group.
existing=$(kafka-console-consumer --bootstrap-server "${BOOTSTRAP}" --topic "${TOPIC}" \
    --from-beginning --max-messages 1 --timeout-ms 15000 2>/dev/null | wc -l || true)
if [ "${existing:-0}" -gt 0 ]; then
    log "Topic already contains messages - seeding skipped."
    exit 0
fi

count=$(grep -c . "${SEED_FILE}" || true)
log "Topic is empty - producing ${count} sample events from ${SEED_FILE} ..."
kafka-console-producer --bootstrap-server "${BOOTSTRAP}" --topic "${TOPIC}" \
    --producer-property acks=all < "${SEED_FILE}"
log "Seeding completed."
