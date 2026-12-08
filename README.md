# aws-eks-terraform

Cluster **Kubernetes sur AWS (EKS)** entièrement décrit en **Terraform**, déployé par **GitHub Actions sans aucune clé AWS stockée** (OIDC), avec state distant, scans de sécurité, test automatique du cluster et garde-fous financiers.

## Ce que fait le projet

```
GitHub Actions ──OIDC──> rôle IAM (plan : lecture seule / apply : environnement "aws" uniquement)
      │
      ├─ CI : fmt · validate · tflint · scan Trivy · plan (résumé dans la PR)
      ├─ Deploy (manuel) : apply ──> test du cluster (nœuds Ready + appli de test) ── ou destroy
      └─ Nightly : destroy automatique à 22h si le cluster a été oublié

Terraform ──> S3 (state versionné, chiffré KMS, verrou natif S3)
          ──> VPC 2 AZ (sous-réseaux publics + privés)
          ──> EKS (access entries IAM, journaux d'audit, add-ons gérés)
               └─ node group managé Spot (t3.medium / t3a.medium), IMDSv2 obligatoire
```

| Dossier | Rôle |
|---|---|
| `bootstrap/` | À lancer une fois : bucket de state, fournisseur OIDC GitHub, rôles IAM `plan` et `apply`, budget d'alerte |
| `infra/` | VPC + cluster EKS + node group, modules `terraform-aws-modules` |
| `k8s/` | Application de test durcie (non root, lecture seule, Pod Security « restricted ») |
| `.github/workflows/` | CI, déploiement manuel, destruction programmée |

## Sécurité

- **Pas de clé d'accès** : GitHub obtient des identifiants temporaires via OIDC.
- **Pas d'escalade de privilèges** : le rôle de déploiement est plafonné par une *permissions boundary*. Il ne peut ni créer d'utilisateur ou de clé d'accès, ni modifier ses propres droits, ni créer un rôle sans la boundary des charges de travail (`bootstrap/garde-fous-iam.tf`).
- **Boundary des charges de travail** : tous les rôles créés par Terraform (cluster, nœuds, pods) sont plafonnés : aucune gestion IAM, aucun accès au state Terraform ni à sa clé KMS.
- **Moindre privilège pour les pods (EKS Pod Identity)** : le pod `api` du namespace `boutique` ne peut que lire ses propres paramètres SSM, et ne déchiffrer qu'à travers SSM (`infra/modules/pod-iam`). Après chaque déploiement, un Job vérifie qu'il lit son paramètre mais pas celui d'une autre application ni IAM.
- **Politiques testées sans compte AWS** : `terraform test` avec un fournisseur simulé vérifie à chaque push l'absence de joker, les conditions de confiance et les garde-fous.
- **Moindre privilège par étape** : le rôle `plan` est en lecture seule ; le rôle `apply` n'est utilisable que par les jobs de l'environnement GitHub `aws` (protégeable par une validation manuelle), sessions d'une heure.
- **State protégé** : S3 versionné, chiffré par une clé KMS dédiée (rotation automatique), accès public bloqué, HTTPS obligatoire.
- **Cluster** : authentification par access entries IAM (`authentication_mode = API`), journaux `audit` et `authenticator`, IMDSv2 obligatoire sur les nœuds (un pod ne peut pas récupérer les identifiants de l'instance).
- **Code** : chaque modification passe par `terraform validate`, `tflint` et un scan **Trivy** (échec sur HIGH/CRITICAL).

## Coûts

| Élément | Prix approximatif |
|---|---|
| Plan de contrôle EKS | 0,10 $/h |
| 2 nœuds Spot t3.medium | ~0,03 $/h |
| Clé KMS du state | 1 $/mois |
| S3, logs (3 jours) | quelques centimes |

Une session de test d'une heure coûte environ **0,15 $**. Garde-fous : budget avec alertes e-mail et destruction automatique chaque soir.

## Utilisation

1. **Bootstrap** (une fois, dans AWS CloudShell, région Stockholm, eu-north-1) :
   ```bash
   git clone https://github.com/HayoubMouffok/aws-eks-terraform.git
   cd aws-eks-terraform && bash scripts/bootstrap-cloudshell.sh mon.email@exemple.com
   ```
2. Copier les valeurs affichées dans **Settings → Secrets and variables → Actions → Variables** : `TF_STATE_BUCKET`, `AWS_PLAN_ROLE_ARN`, `AWS_APPLY_ROLE_ARN` (et `ADMIN_PRINCIPAL_ARN` pour accéder au cluster depuis son poste).
3. Créer l'environnement GitHub **`aws`** (Settings → Environments).
4. **Actions → Deploy → Run workflow → apply**, puis **destroy** une fois terminé.

## Choix et limites

- **Pas de NAT Gateway** (~35 $/mois) : nœuds dans des sous-réseaux publics, sans aucun port ouvert depuis Internet. En production : nœuds en sous-réseaux privés + NAT ou endpoints VPC.
- **API EKS publique** (protégée par IAM) pour que les runners GitHub puissent l'atteindre. En production : restreindre les plages d'IP ou utiliser des runners dans le VPC.
- **Rôle `apply` aux droits larges** : le module EKS crée des rôles, des groupes de sécurité et des clés KMS ; ces droits sont plafonnés par une permissions boundary plutôt que réduits à une liste fermée, plus fragile à maintenir.
