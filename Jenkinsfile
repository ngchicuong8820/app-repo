pipeline {
    agent any

    options {
        timeout(time: 30, unit: 'MINUTES')
        disableConcurrentBuilds()
    }

    environment {
        // Một image chung cho cả backend và frontend (K8s ghi đè command cho từng Deployment)
        DOCKER_IMAGE = "ngchicuong8820/lab1-app"
        IMAGE_TAG = "v${env.BUILD_NUMBER}"
        GITOPS_REPO = "github.com/ngchicuong8820/lab1-gitops.git"
        GITOPS_MANIFEST = "apps/lab1-app.yaml"
        APP_URL = "http://host.docker.internal:8501"
        TRIVY_VERSION = "v0.58.1"
        DOCKER_VERSION = "24.0.9"

        DOCKER_CRED_ID = 'docker-creds'
        GITHUB_CRED_ID = 'github-token'
    }

    stages {
        stage('1. Checkout Code') {
            steps { checkout scm }
        }

        stage('1.5. Prepare Tools') {
            steps {
                sh '''
                set -e
                mkdir -p ./bin

                echo "Đang tải Trivy CLI ${TRIVY_VERSION}..."
                curl -sfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh | sh -s -- -b ./bin ${TRIVY_VERSION}

                echo "Đang tải Docker CLI ${DOCKER_VERSION}..."
                ARCH=$(uname -m)
                if [ "$ARCH" = "aarch64" ] || [ "$ARCH" = "arm64" ]; then
                    DOCKER_ARCH=aarch64
                else
                    DOCKER_ARCH=x86_64
                fi
                curl -sSfL -o docker.tgz https://download.docker.com/linux/static/stable/${DOCKER_ARCH}/docker-${DOCKER_VERSION}.tgz
                tar -xzf docker.tgz
                mv docker/docker ./bin/
                chmod +x ./bin/docker
                rm -rf docker docker.tgz
                '''
            }
        }

        stage('2. Code & IaC Security (SAST/SCA)') {
            failFast true
            parallel {
                stage('SAST & SCA (Trivy)') {
                    steps {
                        sh './bin/trivy fs ./ --skip-dirs bin --scanners vuln,secret,misconfig --exit-code 0'
                    }
                }
                stage('IaC Scan') {
                    steps {
                        sh './bin/trivy config ./ --skip-dirs bin --exit-code 0 --severity HIGH,CRITICAL'
                    }
                }
            }
        }

        stage('3. Build Image') {
            steps {
                sh "./bin/docker build -t ${DOCKER_IMAGE}:${IMAGE_TAG} ."
            }
        }

        stage('4. Container Security') {
            steps {
                sh "./bin/trivy image --exit-code 0 --severity HIGH,CRITICAL ${DOCKER_IMAGE}:${IMAGE_TAG}"
            }
        }

        stage('5. Push Registry') {
            steps {
                withCredentials([usernamePassword(credentialsId: env.DOCKER_CRED_ID, passwordVariable: 'DOCKER_PASS', usernameVariable: 'DOCKER_USER')]) {
                    sh '''
                    set -e
                    echo "$DOCKER_PASS" | ./bin/docker login -u "$DOCKER_USER" --password-stdin
                    ./bin/docker push ${DOCKER_IMAGE}:${IMAGE_TAG}
                    ./bin/docker logout
                    '''
                }
            }
        }

        stage('6. Update GitOps Manifest') {
            steps {
                // github-token là credential kiểu "Secret text"
                withCredentials([string(credentialsId: env.GITHUB_CRED_ID, variable: 'GIT_TOKEN')]) {
                    // Chuỗi nháy đơn: biến do shell mở rộng -> token không bị Groovy nội suy vào log
                    sh '''
                    set -e
                    rm -rf gitops-temp
                    git clone "https://${GIT_TOKEN}@${GITOPS_REPO}" gitops-temp
                    cd gitops-temp

                    # Chỉ cấu hình user trong repo tạm, không ghi đè cấu hình global của Jenkins
                    git config user.name "Jenkins DevSecOps Bot"
                    git config user.email "jenkins@lab.local"

                    if [ ! -f "${GITOPS_MANIFEST}" ]; then
                        echo "Không tìm thấy ${GITOPS_MANIFEST} trong repo GitOps" >&2
                        exit 1
                    fi

                    # Cập nhật tag image mới (cả backend và frontend dùng chung image)
                    sed -i "s|image: ${DOCKER_IMAGE}:.*|image: ${DOCKER_IMAGE}:${IMAGE_TAG}|g" "${GITOPS_MANIFEST}"

                    git add "${GITOPS_MANIFEST}"
                    if git diff --cached --quiet; then
                        echo "Không có thay đổi nào để commit"
                    else
                        git commit -m "chore: release ${IMAGE_TAG} [skip ci]"
                        git push "https://${GIT_TOKEN}@${GITOPS_REPO}" HEAD:main
                    fi
                    '''
                }
            }
        }

        stage('7. Dynamic Application Security Testing (DAST)') {
            steps {
                // Lưu ý: ArgoCD cần thời gian sync bản mới; DAST chỉ cảnh báo, không chặn pipeline.
                // owasp/zap2docker-stable đã bị gỡ khỏi Docker Hub -> dùng image chính thức mới.
                sh '''
                echo "Quét DAST vào ứng dụng frontend: ${APP_URL}"
                ./bin/docker run --rm ghcr.io/zaproxy/zaproxy:stable zap-baseline.py -t ${APP_URL} -I || true
                '''
            }
        }
    }

    post {
        always {
            // Xóa image local để không đầy ổ đĩa, rồi dọn sạch workspace (kể cả file ẩn như .git)
            sh '[ -x ./bin/docker ] && ./bin/docker rmi ${DOCKER_IMAGE}:${IMAGE_TAG} || true'
            deleteDir()
        }
    }
}
