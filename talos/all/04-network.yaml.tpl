apiVersion: v1alpha1
kind: LinkConfig
name: {{ .Node.Data.networkInterface }}
addresses:
    - address: {{ .Node.Data.networkAddress }}
routes:
    - gateway: {{ .Node.Data.networkGateway }}
