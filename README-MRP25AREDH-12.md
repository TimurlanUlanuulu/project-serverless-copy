# SERVERLESS MEMOAPP

## OVERVIEW
This project implements a serverless memo application  built using AWS services and managed via Terraform for Infrastructure as Code (IaC).

The backend is composed of Lambda functions (Node.js 20.x with Express) exposed through API Gateway, secured by AWS Cognito for authentication, and stores user data in DynamoDB.
The frontend (React + Vite) is hosted on S3 and globally distributed via CloudFront.

The CI/CD pipeline is powered by GitHub Actions with OpenID Connect (OIDC) for secure AWS access.
Each push to a feature or main branch triggers automated infrastructure provisioning, backend packaging, and frontend deployment.

## ARCHITECTURE
### Core Serverless Architecture

| LAYER              | AWS SERVICE                    | DESCRIPTION                                                                                                                          |
| ------------------ | ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------ |
| **Frontend**       | CloudFront + S3                | Hosts and globally distributes the React + Vite static build.                                                                        |
| **Authentication** | Cognito User Pool              | Handles email-based user signup/signin and JWT issuance.                                                                             |
| **Backend API**    | API Gateway + Lambda (Express) | Manages memo creation, retrieval, and updates per authenticated user; includes business logic and Cognito JWT validation middleware. |
| **Database**       | DynamoDB                       | Stores user-scoped memo data, supporting low-latency, scalable access.                                                               |

![Architecture Diagram](imgs/architecture.svg)

This setup forms a fully serverless and event-driven architecture, eliminating the need for traditional servers while ensuring scalability, cost efficiency, and high availability.
> Note: For this project, we focus on the core functional architecture. In production systems, this foundation is often extended with EventBridge, SQS, and CloudWatch for async workflows, job orchestration, and monitoring.
![Complex Architecture Diagram](imgs/complex_architecture.png)

## INFRASTRUCTURE AS CODE (IaC)
Infrastructure provisioning is implemented using Terraform for declarative and state-driven deployment across all AWS resources.
In enterprise setups, AWS CDK is often used instead, especially when teams prefer imperative, code-based IaC in TypeScript or Python for higher-level abstractions or dynamic constructs.
Terraform was selected here for its predictable state handling, CI/CD compatibility across environments and team-friendly review process.

## DEPLOYMENT & EXECUTION
### Prerequisites
- AWS Account with admin or DevOps IAM Role
- AWS CLI configured (aws configure)
- Terraform ≥ 1.8.5
- Node.js ≥ 18
- GitHub Actions OIDC role configured for deployment

### Folder Structure 
<img src="imgs/folder_structure.png" alt="Folder Structure" width="20%">

##### Folder Breakdown
###### backend/
Serverless API logic and Lambda handlers.
- **apps/** → Express apps for different access levels (public, authenticated, etc.)  
- **common/** → Shared AWS + Express helpers (like DynamoDB client)  
- **middleware/** → Reusable Express middleware (e.g., auth checks)  
- **services/** → Business logic modules (e.g., memo, stats)  
- **dist/** → Compiled JavaScript output used by Lambda
- **node_modules/** → Installed Node.js dependencies managed by npm  
- **handler.ts**, **handler-public.ts** → Lambda entry points for API Gateway routes  
- **Dockerfile**, **docker-compose.yml** → Local development and testing setup 

###### frontend/
React web app built with Vite.
- **src/** → UI components, app entry (`main.tsx`), styles, and configuration  
- **.env** → Generated dynamically in CI/CD for API and Cognito environment variables  
- **dist/** → Production build output deployed to S3 and served via CloudFront  
- **node_modules/** → Installed frontend dependencies managed by npm  
- **turn_back_env.sh** → Script to reset `.env` for local development 

###### infra/
Terraform infrastructure-as-code.
- **main.tf**, **variables.tf**, **outputs.tf** → Core Terraform configuration files defining AWS resources and outputs  
- **backend-auth.zip**, **backend-public.zip** → Packaged Lambda deployment artifacts for authenticated and public APIs  
- **terraform.tfstate** → Terraform state file used to track and manage remote infrastructure resources  

###### scripts/
Shell scripts for automation (e.g., environment bootstrapping).
- **bootstrap.sh** → Injects environment-specific variables into the frontend during CI builds using `sed` replacements (e.g., API URLs, Cognito IDs). Values are sourced from Terraform outputs passed into the CI environment.  

### Local Execution steps
#### Clone repo
git clone https://github.com/312school/serverless-memo-25a-redhat.git
cd serverless-memo-25a-redhat
#### Backend
cd backend && npm install && npm run build && npm run bundle
#### Infrastructure
cd ../infra && terraform init && terraform apply -auto-approve
#### Frontend
cd ../frontend && npm install && npm run build

## CI/CD PIPELINE
Triggered automatically on:
- `push` to `main`
- `push` to `feature/MRP25AREDH-12-serverlessapp`

### Pipeline Overview
1. Checkout & OIDC Auth – Authenticates GitHub Actions runner via AWS OIDC role.
2. Backend Build & Bundle – Builds and zips Lambda artifacts using esbuild.
3. Terraform Apply – Provisions AWS infrastructure and exports resource outputs.
4. Bootstrap Environment – Dynamically generates .env with Terraform outputs.
5. Frontend Build & Deploy – Builds React/Vite app and syncs to S3 bucket.
6. CloudFront Invalidation – Flushes CDN cache to ensure the latest deployment is served globally.

### CI/CD Workflow
Key Steps:
	1.	Checkout & AWS OIDC Auth — GitHub Actions assumes AWS IAM role via OIDC.
	2.	Backend Build & Bundle — Node.js Express app is compiled and prepared for deployment.
	3.	Terraform Deploy (with Packaging) — Initializes remote backend, zips Lambda source code, applies IaC, provisions resources.
	4.	Extract Outputs — Cognito IDs, API URL, CloudFront domain exported as env vars.
	5.	Frontend Build — Generates .env dynamically from Terraform outputs, builds React app.
	6.	Deploy to S3 + CloudFront — Syncs static assets and invalidates cached versions.

<img src="imgs/workflow.png" alt="CI/CD Workflow Visual" width="50%">

## ISSUES & RESOLUTIONS
| **Issue**                                                  | **Root Cause**                                                                                                                           | **Resolution / Action Taken**                                                                                                                             |
| ---------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Cognito User Pool not initializing correctly**           | Misconfigured Cognito resource references and missing dependencies during first-time deployment caused “User pool does not exist” errors | Re-applied Terraform with corrected resource order; verified successful creation using default Cognito settings and confirmed working authentication flow |
| **TypeScript build errors (TS6305, TS2688)**               | Missing type definitions (`vite/client`, `@types/node`) and outdated compiler references                                                 | Added `vite-env.d.ts` file, installed `@types/node`, and aligned TypeScript configs for Vite + React build compatibility                                  |
| **Vite client type resolution error**                      | The compiler couldn’t locate `vite/client` definitions due to missing dependency and incorrect `tsconfig.json` setup                     | Installed `vite` as a dev dependency and ensured `"types": ["vite/client"]` in `tsconfig.json`                                                            |
| **CORS configuration issue**                               | API Gateway initially lacked proper CORS setup for client-side requests                                                                  | Added `cors_configuration` block to `aws_apigatewayv2_api` resource, allowing required origins, methods, and headers                                      |
| **API Gateway route mismatches**                           | Dynamic routes under `/memo` were not properly recognized by the gateway due to missing explicit route keys                              | Declared explicit route keys (`GET /memo`, `POST /memo`, `POST /memo/delete`, `GET /memo/{proxy+}`) in Terraform to ensure consistent Lambda integration  |
| **Node.js 18 unsupported for Lambda runtime**              | AWS deprecated Node.js 18.x for new Lambda deployments                                                                                   | Upgraded Lambda runtime to **Node.js 20.x** and validated dependency compatibility with Express and AWS SDK                                               |
| **Frontend environment variables not injecting correctly** | `.env` values were static placeholders and not dynamically updated during CI/CD                                                          | Updated `bootstrap.sh` to generate `.env` from Terraform outputs and verified variable substitution in `vite build`                                       |
| **S3 bucket already exists**                               | The `memoapp-dev-frontend` bucket was pre-created from a previous deployment                                                             | Imported the existing bucket into Terraform state using `terraform import` to prevent recreation conflicts                                                |
| **DynamoDB table already exists**                          | The `memoapp-table` resource existed outside Terraform management                                                                        | Imported the existing DynamoDB table into Terraform state and ensured consistent naming in the IaC definition                                             |

## KEY OUTPUTS

| RESOURCE                | OUTPUT                                                   |
| ----------------------- | -------------------------------------------------------- |
| API Gateway             | `https://midhfaig86.execute-api.us-east-1.amazonaws.com` |
| Cognito User Pool ID    | `us-east-1_Vb77zOyqY`                                    |
| Cognito Client ID       | `60j0rrkqpnkv68odnatnvoku6a`                             |
| DynamoDB Table          | `memoapp-table`                                          |
| Frontend S3 Bucket      | `memoapp-dev-frontend`                                   |
| CloudFront Distribution | `d2wkp4nhj62ew2.cloudfront.net`                          |
| CF Distribution ID      | `E3E2M8X9GOS09S`                                         |
| Route 53 Domain         | `memoapp.312redhat.com`                                  |

## NEXT STEPS
Future enhancement:
Integrate federated login using external identity providers such as Google or Facebook through Cognito Federation.
This will allow users to sign in using existing credentials while maintaining a single Cognito-backed JWT flow.

## RESOURCES & REFERENCES
- [Terraform AWS Provider Docs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [Terraform AWS Provider Docs - Lambda function](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lambda_function#basic-function-with-nodejs)   
- [Serverless Patterns Collection](https://serverlessland.com/patterns)  
- [AWS Cognito Documentation](https://docs.aws.amazon.com/cognito/latest/developerguide/cognito-user-pools.html)  
- [AWS CDK GitHub Repository](https://github.com/aws/aws-cdk)  
- [Stack Overflow Discussion on error TS2688](https://stackoverflow.com/questions/76724585/vercel-vite-cannot-find-type-definition-for-vite-client)  
- [GitHub TypeScript Issue Discussion](https://github.com/microsoft/TypeScript/issues/54629)  
- [AWS Amplify Repository Build Failure Issue Discussed](https://github.com/aws-amplify/amplify-js/issues/9866)
- [AWS Sample GitHub Repository](https://github.com/aws-samples/aws-serverless-using-aws-cdk)  