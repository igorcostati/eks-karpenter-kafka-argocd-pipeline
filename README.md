# Referência DevOps e AWS — EKS, Karpenter, Kafka e ArgoCD

Referência prática para criação de infraestrutura com EKS + Karpenter (auto-scaling), Kafka via Strimzi, aplicações Node.js e backend .NET, provisionada com Terraform.

## Visão geral do projeto

Este repositório contém:
- Infra AWS e EKS em `terraform/`
- Deploys Kubernetes em `kubernetes/`
- Kafka/Strimzi + apps de producer/consumer em `strimzi/`
- Backend .NET em `apps/backend/YoutubeLiveApp/`
- Frontend Next.js em `apps/frontend/youtube-live-app/`
- Automação Ansible em `ansible/`

## Pré-requisitos

- AWS CLI autenticado (`aws configure`)
- Terraform >= 1.0
- `kubectl`
- `eksctl`
- Docker
- (Opcional para fallback) Helm

## Variáveis recomendadas

Antes de executar os passos, exporte variáveis para evitar repetição:

```bash
export AWS_REGION="us-east-1"
export AWS_ACCOUNT_ID="211125353609"
export CLUSTER_NAME="company-project-system-eks-cluster"
export ECR_BASE="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/company-project-system"
```

## 1) Provisionar EKS com Terraform (sem Karpenter)

```bash
cd terraform/main-stack
terraform init
terraform plan
terraform apply
```

**Recursos principais criados:**
- VPC com subnets públicas/privadas em 2 AZs
- EKS Cluster (v1.31)
- Node Group inicial
- OIDC Provider
- Repositórios ECR

Tempo médio: ~20 min

## 2) Habilitar Karpenter

Com o cluster já criado:

```bash
cd terraform/main-stack
terraform apply -var="enable_karpenter=true"
```

**Recursos Karpenter:**
- Controller (Helm)
- IAM Roles e permissões
- CRDs (`NodeClaim`, `EC2NodeClass`, `NodePool`)
- NodePool padrão para `us-east-1a`/`us-east-1b`

Tempo médio: ~5 min

## 3) Validar Karpenter e auto-scaling

```bash
kubectl get pods -n kube-system | grep karpenter
kubectl get nodepool

# teste de scale-out
kubectl create deployment nginx --image=nginx --replicas=10
kubectl get nodes -w
```

## 4) Instalar Strimzi + Kafka

```bash
kubectl create namespace kafka
kubectl create -f "https://strimzi.io/install/latest?namespace=kafka" -n kafka
```

### 4.1) Configurar EBS CSI Driver (necessário para volumes)

```bash
eksctl create iamserviceaccount \
    --name ebs-csi-controller-sa \
    --namespace kube-system \
    --cluster "$CLUSTER_NAME" \
    --role-name AmazonEKS_EBS_CSI_DriverRole \
    --role-only \
    --attach-policy-arn arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy \
    --approve

eksctl create addon \
    --cluster "$CLUSTER_NAME" \
    --name aws-ebs-csi-driver \
    --version latest \
    --service-account-role-arn arn:aws:iam::${AWS_ACCOUNT_ID}:role/AmazonEKS_EBS_CSI_DriverRole \
    --force
```

Se o add-on falhar, use fallback com Helm:

```bash
helm install aws-ebs-csi-driver aws-ebs-csi-driver/aws-ebs-csi-driver \
    -n kube-system \
    --set controller.serviceAccount.annotations."eks\.amazonaws\.com/role-arn"=arn:aws:iam::${AWS_ACCOUNT_ID}:role/AmazonEKS_EBS_CSI_DriverRole
```

### 4.2) Subir cluster Kafka (Strimzi)

```bash
cd strimzi
kubectl apply -f manifests/kafka.cluster.yml -f manifests/kafka.controller.yml -f manifests/kafka.broker.yml -n kafka
kubectl get svc -n kafka
```

## 5) Build e push das imagens para ECR

### 5.1) Login no ECR

```bash
aws ecr get-login-password --region "$AWS_REGION" | docker login --username AWS --password-stdin "${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
```

### 5.2) Consumer (Node.js)

```bash
cd strimzi
docker build -f node-api-consumer/Dockerfile -t "$ECR_BASE/consumer:v2.0" node-api-consumer/
docker push "$ECR_BASE/consumer:v2.0"
```

### 5.3) Producer (Node.js)

```bash
cd strimzi
docker build -f node-api-producer/Dockerfile -t "$ECR_BASE/producer:v2.0" node-api-producer/
docker push "$ECR_BASE/producer:v2.0"
```

### 5.4) Backend (.NET)

```bash
cd apps
docker build -f backend/YoutubeLiveApp/Dockerfile -t "$ECR_BASE/backend:v2.0" backend/
docker push "$ECR_BASE/backend:v2.0"
```

## 6) Deploy dos apps de teste Kafka

Atualize o contexto do `kubectl` e aplique os manifests:

```bash
aws eks update-kubeconfig --region "$AWS_REGION" --name "$CLUSTER_NAME"

cd strimzi
kubectl apply -f manifests/consumer.yml -f manifests/producer.yml -n kafka
```

## 7) Testar producer/consumer

```bash
kubectl run nginx --image=nginx

# envio de mensagem
kubectl exec -it nginx -- curl -X POST -H "Content-type: application/json" \
    -d '{"topic": "devops-topic", "message": "Que aula!"}' \
    http://10.0.0.133:3000/send/

# consumo de mensagem
kubectl exec -it nginx -- curl -X GET -H "Content-type: application/json" \
    "http://10.0.0.168:3000/consume?topic=devops-topic"

# logs do consumer
kubectl logs -n kafka -f deployment/consumer
```

Teste contínuo (opcional):

```bash
while true; do
    kubectl exec -it nginx -- curl -X POST -H "Content-type: application/json" \
        -d '{"topic": "devops-topic", "message": "Que aula!"}' \
        http://10.0.0.133:3000/send/
    sleep 1
done
```

## 8) Teardown (ordem recomendada)

### 8.1) Limpar recursos Kubernetes manuais

```bash
kubectl delete pod nginx --ignore-not-found=true
kubectl delete deployment -n kafka --all --ignore-not-found=true
kubectl delete kafka -n kafka --all --ignore-not-found=true
sleep 10
kubectl delete namespace kafka --grace-period=30
```

### 8.2) Desabilitar Karpenter e destruir Terraform

```bash
cd terraform/main-stack
terraform apply -var="enable_karpenter=false" -auto-approve
terraform destroy
```

### ⚠️ Se travar em finalizers do `EC2NodeClass`

```bash
# 1) Remover workloads que usam nós do Karpenter
kubectl delete deployment nginx -n default --ignore-not-found=true

# 2) Remover NodePools
kubectl delete nodepool --all

# 3) Aguardar NodeClaims zerarem
kubectl get nodeclaim -w

# 4) Remover finalizer manualmente
kubectl patch ec2nodeclass default -p '{"metadata":{"finalizers":null}}' --type=merge

# 5) Tentar destroy novamente
cd terraform/main-stack
terraform destroy -var="enable_karpenter=true"
```

Ordem segura: Workloads → NodePools → NodeClaims → Terraform destroy

## Notas rápidas

- `enable_karpenter=true`: habilita Karpenter (CRDs + controller + nodepool)
- `enable_karpenter=false`: desabilita Karpenter para facilitar `destroy`
- NodePool padrão pode ser ajustado em `terraform/main-stack/manifests/karpenter.node-pool.yml`

## ArgoCD

Guia oficial de instalação:
- https://argo-cd.readthedocs.io/en/stable/getting_started/