#!/usr/bin/env bash
helm uninstall otel-demo -n otel-demo || true
helm uninstall monitoring -n monitoring || true
kubectl delete ns otel-demo monitoring || true
