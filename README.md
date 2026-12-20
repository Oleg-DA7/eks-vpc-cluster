# VPC + EKS-кластер через Terraform

Базова інфраструктура для майбутніх ML-сервісів в AWS:

- **VPC** з public/private підмережами в 3 availability zones і NAT gateway (модуль `terraform-aws-modules/vpc/aws`);
- **EKS-кластер** з двома node group-ами, `cpu-nodes` і `gpu-nodes` (модуль `terraform-aws-modules/eks/aws`);
- state обох конфігурацій зберігається в **S3**, а `eks/` читає output-и VPC через **`terraform_remote_state`**.

## Структура

```
eks-vpc-cluster/
├── vpc/
│   ├── main.tf          # модуль VPC: CIDR, AZ, public/private subnets, NAT gateway
│   ├── variables.tf     # регіон, CIDR, кількість AZ, теги
│   ├── outputs.tf       # vpc_id, public_subnets, private_subnets (+ azs, nat_public_ips)
│   ├── terraform.tf     # версії Terraform/провайдера, provider "aws"
│   └── backend.tf       # S3 backend: vpc/terraform.tfstate
├── eks/
│   ├── main.tf          # модуль EKS: кластер, addon-и, node group-и cpu-nodes і gpu-nodes
│   ├── variables.tf     # назва кластера, версія K8s, типи й кількість інстансів
│   ├── outputs.tf       # endpoint, node group-и, команда для kubectl
│   ├── terraform.tf     # версії Terraform/провайдера, provider "aws"
│   ├── backend.tf       # S3 backend: eks/terraform.tfstate
│   └── data.tf          # terraform_remote_state "vpc" — читає output-и VPC
└── README.md
```

## Архітектура

```
                          Internet
                             │
                     ┌───────┴────────┐
                     │ Internet GW    │
┌────────────────────┴────────────────┴─────────────────────── VPC 10.0.0.0/16 ──┐
│  public  10.0.48.0/24      10.0.49.0/24      10.0.50.0/24    (load balancer-и)  │
│            │ NAT GW (один на VPC)                                               │
│  private 10.0.0.0/20       10.0.16.0/20      10.0.32.0/20                       │
│          ┌──────────────────────────────────────────────┐                       │
│          │ EKS control plane ENI                        │                       │
│          │ cpu-nodes  (t3.small × 2)  workload=cpu      │                       │
│          │ gpu-nodes  (t3.small × 1)  workload=gpu      │                       │
│          │            taint nvidia.com/gpu=true:NoSchedule                      │
│          └──────────────────────────────────────────────┘                       │
│            eu-north-1a        eu-north-1b        eu-north-1c                    │
└─────────────────────────────────────────────────────────────────────────────────┘
```

**Чому вузли в private subnets.** Це production-like варіант: worker nodes не мають публічних IP і не доступні з інтернету напряму. Образи та оновлення вони отримують через NAT gateway. Public subnets призначені для load balancer-ів (теги `kubernetes.io/role/elb`). API-сервер кластера має публічний endpoint, щоб `kubectl` працював з локального комп'ютера.

**Зв'язок `vpc/` → `eks/`.** Кореневого `main.tf` немає: конфігурації запускаються окремо. `vpc/` записує state в `s3://mlops-tfstate-shadrunov/vpc/terraform.tfstate`. `eks/data.tf` читає цей state через `data "terraform_remote_state" "vpc"` і бере з нього `vpc_id` та `private_subnets`.

## GPU node group

`gpu-nodes` у цій роботі **імітує** GPU-пул: використовуються інстанси `t3.small` без GPU. Причини:

- GPU-інстанси (`g4dn.xlarge` і подібні) коштують від ~$0.53/год за вузол;
- у нових AWS-акаунтах квота на GPU-інстанси (G and VT instances) за замовчуванням дорівнює 0 vCPU, її збільшення потребує запиту в підтримку.

Принцип поділу навантажень при цьому реалізовано повністю:

| | cpu-nodes | gpu-nodes |
|---|---|---|
| Призначення | системні поди, API, препроцесинг | ML-навантаження (training / inference) |
| Мітка | `workload=cpu` | `workload=gpu` |
| Taint | — | `nvidia.com/gpu=true:NoSchedule` |
| Хто туди потрапляє | будь-які поди | лише поди з toleration до taint-у та `nodeSelector: workload=gpu` |

Перехід на реальний GPU — зміна двох змінних, без змін у коді:

```bash
terraform apply -var='gpu_instance_types=["g4dn.xlarge"]' -var='gpu_ami_type=AL2023_x86_64_NVIDIA'
```

AMI `AL2023_x86_64_NVIDIA` уже містить драйвери NVIDIA. Для реального використання GPU в подах потрібно ще встановити NVIDIA device plugin.

## Вартість

Орієнтовно в `eu-north-1`, поки інфраструктура запущена:

| Ресурс | ~$/год |
|---|---|
| EKS control plane (standard support) | 0.10 |
| NAT gateway + Elastic IP | 0.05 |
| 3 × t3.small (2 cpu + 1 gpu) | 0.07 |
| EBS-диски вузлів (3 × 20 GB) | 0.01 |
| **Разом** | **~0.23/год** (~$5.5/добу) |

Після перевірки ресурси потрібно **обов'язково видалити** (крок 8).

---

## Запуск

Усі команди виконуються в Linux-терміналі (у Windows — WSL2, Ubuntu).

### 1. Встановити інструменти

```bash
# Terraform (офіційний репозиторій HashiCorp)
sudo apt-get update && sudo apt-get install -y gnupg software-properties-common curl unzip
wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" \
  | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt-get update && sudo apt-get install -y terraform

# AWS CLI v2
curl -sSLo /tmp/awscliv2.zip "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip"
unzip -q /tmp/awscliv2.zip -d /tmp && sudo /tmp/aws/install --update

# kubectl
curl -sSLO "https://dl.k8s.io/release/$(curl -sL https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
sudo install -m 0755 kubectl /usr/local/bin/kubectl && rm kubectl

terraform version && aws --version && kubectl version --client
```

### 2. Налаштувати доступ до AWS

1. У консолі AWS: **IAM → Users → Create user** `terraform`, **Attach policies directly** → `AdministratorAccess`.
2. Відкрити користувача → **Security credentials → Create access key** → *Command Line Interface (CLI)*. Зберегти Access key і Secret access key.
3. Створити профіль AWS CLI:

```bash
aws configure --profile goit-terraform
# AWS Access Key ID:     <ключ>
# AWS Secret Access Key: <секрет>
# Default region name:   eu-north-1
# Default output format: json

aws sts get-caller-identity --profile goit-terraform   # перевірка: має показати ваш Account і arn користувача terraform
```

### 3. Створити S3-бакет для state (один раз)

```bash
BUCKET=mlops-tfstate-shadrunov
REGION=eu-north-1
export AWS_PROFILE=goit-terraform

aws s3api create-bucket --bucket $BUCKET --region $REGION \
  --create-bucket-configuration LocationConstraint=$REGION
aws s3api put-bucket-versioning --bucket $BUCKET --versioning-configuration Status=Enabled
aws s3api put-public-access-block --bucket $BUCKET \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
```

Імена S3-бакетів глобально унікальні. Якщо `mlops-tfstate-shadrunov` зайняте, оберіть інше ім'я й замініть його в трьох місцях: `vpc/backend.tf`, `eks/backend.tf`, `eks/data.tf`.

### 4. Створити VPC

```bash
cd vpc
terraform init
terraform plan
terraform apply        # підтвердити: yes  (~2–3 хв)
terraform output
```

### 5. Створити EKS-кластер

```bash
cd ../eks
terraform init
terraform plan
terraform apply        # підтвердити: yes  (~12–18 хв)
terraform output
```

### 6. Підключитися до кластера

```bash
aws eks --region eu-north-1 update-kubeconfig --name mlops-eks --profile goit-terraform
kubectl get nodes
```

Очікуваний результат: 3 вузли в статусі `Ready`.

```bash
kubectl get nodes -L workload,node-group                                  # мітки node group-ів
kubectl describe nodes -l workload=gpu | grep -A1 Taints                  # taint на gpu-nodes
kubectl get pods -A -o wide                                               # системні поди — лише на cpu-nodes
```

### 7. (Опційно) Перевірити ізоляцію навантажень

```bash
# Звичайний под: потрапить лише на cpu-nodes (taint не пускає його на gpu-nodes)
kubectl run cpu-test --image=busybox --restart=Never -- sleep 300

# «GPU»-под: toleration + nodeSelector — потрапить лише на gpu-nodes
kubectl run gpu-test --image=busybox --restart=Never \
  --overrides='{"spec":{"nodeSelector":{"workload":"gpu"},"tolerations":[{"key":"nvidia.com/gpu","operator":"Equal","value":"true","effect":"NoSchedule"}]}}' \
  -- sleep 300

kubectl get pods -o wide        # колонка NODE: cpu-test → cpu-nodes, gpu-test → gpu-nodes
kubectl delete pod cpu-test gpu-test
```

### 8. Видалити ресурси

Порядок важливий: EKS залежить від VPC, тому спочатку видаляється кластер, потім мережа.

```bash
cd eks
terraform destroy      # ~10–15 хв

cd ../vpc
terraform destroy      # ~2–3 хв
```

Перевірка, що платних ресурсів не лишилося:

```bash
export AWS_PROFILE=goit-terraform AWS_REGION=eu-north-1
aws eks list-clusters                                                        # "clusters": []
aws ec2 describe-nat-gateways --filter Name=state,Values=available --query 'NatGateways[].NatGatewayId'   # []
aws ec2 describe-addresses --query 'Addresses[].PublicIp'                   # []
aws ec2 describe-instances --filters Name=instance-state-name,Values=running --query 'Reservations[].Instances[].InstanceId'  # []
```

S3-бакет зі state коштує копійки, його можна лишити для наступних робіт. Повне видалення бакета (разом з усіма версіями об'єктів) робиться в консолі: **S3 → бакет → Empty → Delete**.

## Результати виконання

Перевірено в акаунті AWS, регіон `eu-north-1`, Terraform v1.17.3, AWS CLI v2.44, kubectl v1.36.

| Етап | Результат |
|---|---|
| `vpc/` — `terraform apply` | 23 ресурси: VPC `10.0.0.0/16`, 3 AZ (`eu-north-1a/b/c`), 3 public + 3 private subnets, 1 NAT gateway |
| `eks/` — `terraform apply` | 42 ресурси: кластер `mlops-eks` (Kubernetes 1.36), addon-и, node group-и `cpu-nodes` і `gpu-nodes`; VPC отримано через `terraform_remote_state` |
| `aws eks update-kubeconfig` | контекст `arn:aws:eks:eu-north-1:…:cluster/mlops-eks` додано в `~/.kube/config` |
| `kubectl get nodes` | 3 вузли `Ready`: 2 × `workload=cpu` (cpu-nodes), 1 × `workload=gpu` (gpu-nodes) |
| Taint на gpu-nodes | `nvidia.com/gpu=true:NoSchedule` |
| Тест ізоляції | `cpu-test` → cpu-вузол, `gpu-test` (toleration + nodeSelector) → gpu-вузол |
| IP вузлів | `10.0.x.x` з private subnets — вузли не мають публічних адрес |
| `terraform destroy` | `eks/`: 42 destroyed, `vpc/`: 23 destroyed |

### Підключення до кластера, node group-и та тест ізоляції

![kubectl get nodes](screenshots/01-kubectl.jpg)

### Видалення EKS

![terraform destroy eks](screenshots/02-destroy-eks.jpg)

### Видалення VPC

![terraform destroy vpc](screenshots/03-destroy-vpc.jpg)

## Типові проблеми

| Симптом | Причина / рішення |
|---|---|
| `NoSuchBucket` при `terraform init` | не створено S3-бакет (крок 3) або ім'я в `backend.tf` відрізняється |
| `Unable to find remote state` в `eks/` | спочатку потрібно `terraform apply` у `vpc/` |
| `kubectl`: `You must be logged in to the server (Unauthorized)` | kubeconfig створено іншим профілем; повторити крок 6 з `--profile goit-terraform` |
| Вузли `NotReady` | перевірити addon `vpc-cni`: `aws eks describe-addon --cluster-name mlops-eks --addon-name vpc-cni` |
| Помилка про версію Kubernetes | версія недоступна в регіоні: `aws eks describe-cluster-versions --query 'clusterVersions[].clusterVersion'`, змінити `kubernetes_version` |
