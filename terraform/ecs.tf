# ECS Cluster
resource "aws_ecs_cluster" "main" {
  name = "${var.project}-${var.environment}-cluster"

  tags = {
    Name = "${var.project}-${var.environment}-cluster"
  }
}

resource "aws_ecs_cluster_capacity_providers" "main" {
  cluster_name = aws_ecs_cluster.main.name

  capacity_providers = ["FARGATE"]

  default_capacity_provider_strategy {
    base              = 1
    weight            = 100
    capacity_provider = "FARGATE"
  }
}

# Service Discovery Private DNS Namespace (Cloud Map)
resource "aws_service_discovery_private_dns_namespace" "main" {
  name        = "boutique.local"
  description = "Private DNS namespace for Online Boutique ECS services"
  vpc         = aws_vpc.main.id
}

# Local variables to define all microservices and their configurations
locals {
  services = {
    redis = {
      image          = "redis:alpine"
      port           = 6379
      cpu            = 256
      memory         = 512
      is_public_img  = true
      environment    = []
    }
    cartservice = {
      image          = "dev-cartservice"
      port           = 7070
      cpu            = 256
      memory         = 512
      is_public_img  = false
      environment    = [
        { name = "PORT", value = "7070" },
        { name = "REDIS_ADDR", value = "redis.boutique.local:6379" }
      ]
    }
    currencyservice = {
      image          = "dev-currencyservice"
      port           = 7000
      cpu            = 256
      memory         = 512
      is_public_img  = false
      environment    = [
        { name = "PORT", value = "7000" },
        { name = "DISABLE_PROFILER", value = "1" },
        { name = "DISABLE_TRACING", value = "1" }
      ]
    }
    productcatalogservice = {
      image          = "dev-productcatalogservice"
      port           = 3550
      cpu            = 256
      memory         = 512
      is_public_img  = false
      environment    = [
        { name = "PORT", value = "3550" },
        { name = "DISABLE_PROFILER", value = "1" },
        { name = "DISABLE_TRACING", value = "1" }
      ]
    }
    paymentservice = {
      image          = "dev-paymentservice"
      port           = 50051
      cpu            = 256
      memory         = 512
      is_public_img  = false
      environment    = [
        { name = "PORT", value = "50051" },
        { name = "DISABLE_PROFILER", value = "1" },
        { name = "DISABLE_TRACING", value = "1" }
      ]
    }
    shippingservice = {
      image          = "dev-shippingservice"
      port           = 50051
      cpu            = 256
      memory         = 512
      is_public_img  = false
      environment    = [
        { name = "PORT", value = "50051" },
        { name = "DISABLE_PROFILER", value = "1" },
        { name = "DISABLE_TRACING", value = "1" }
      ]
    }
    emailservice = {
      image          = "dev-emailservice"
      port           = 8080
      cpu            = 256
      memory         = 512
      is_public_img  = false
      environment    = [
        { name = "PORT", value = "8080" },
        { name = "DISABLE_TRACING", value = "1" }
      ]
    }
    checkoutservice = {
      image          = "dev-checkoutservice"
      port           = 5050
      cpu            = 256
      memory         = 512
      is_public_img  = false
      environment    = [
        { name = "PORT", value = "5050" },
        { name = "PRODUCT_CATALOG_SERVICE_ADDR", value = "productcatalogservice.boutique.local:3550" },
        { name = "SHIPPING_SERVICE_ADDR", value = "shippingservice.boutique.local:50051" },
        { name = "CART_SERVICE_ADDR", value = "cartservice.boutique.local:7070" },
        { name = "CURRENCY_SERVICE_ADDR", value = "currencyservice.boutique.local:7000" },
        { name = "EMAIL_SERVICE_ADDR", value = "emailservice.boutique.local:8080" },
        { name = "PAYMENT_SERVICE_ADDR", value = "paymentservice.boutique.local:50051" },
        { name = "DISABLE_PROFILER", value = "1" },
        { name = "DISABLE_TRACING", value = "1" }
      ]
    }
    frontend = {
      image          = "dev-frontend"
      port           = 8080
      cpu            = 256
      memory         = 512
      is_public_img  = false
      environment    = [
        { name = "PORT", value = "8080" },
        { name = "PRODUCT_CATALOG_SERVICE_ADDR", value = "productcatalogservice.boutique.local:3550" },
        { name = "CURRENCY_SERVICE_ADDR", value = "currencyservice.boutique.local:7000" },
        { name = "CART_SERVICE_ADDR", value = "cartservice.boutique.local:7070" },
        { name = "SHIPPING_SERVICE_ADDR", value = "shippingservice.boutique.local:50051" },
        { name = "CHECKOUT_SERVICE_ADDR", value = "checkoutservice.boutique.local:5050" },
        { name = "RECOMMENDATION_SERVICE_ADDR", value = "127.0.0.1:8080" },
        { name = "AD_SERVICE_ADDR", value = "127.0.0.1:9555" },
        { name = "SHOPPING_ASSISTANT_SERVICE_ADDR", value = "127.0.0.1:8080" },
        { name = "DISABLE_PROFILER", value = "1" },
        { name = "DISABLE_TRACING", value = "1" }
      ]
    }
  }
}

# CloudWatch Log Groups for each service
resource "aws_cloudwatch_log_group" "services" {
  for_each          = local.services
  name              = "/ecs/${var.project}-${var.environment}-${each.key}"
  retention_in_days = 7

  tags = {
    Name = "${var.project}-${var.environment}-${each.key}-logs"
  }
}

# Service Discovery Services
resource "aws_service_discovery_service" "services" {
  for_each = local.services
  name     = each.key

  dns_config {
    namespace_id = aws_service_discovery_private_dns_namespace.main.id

    dns_records {
      ttl  = 10
      type = "A"
    }

    routing_policy = "MULTIVALUE"
  }

  health_check_custom_config {
    failure_threshold = 1
  }
}

# ECS Task Definitions
resource "aws_ecs_task_definition" "services" {
  for_each                 = local.services
  family                   = "${var.project}-${var.environment}-${each.key}"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = each.value.cpu
  memory                   = each.value.memory
  execution_role_arn       = aws_iam_role.ecs_task_execution_role.arn
  task_role_arn            = aws_iam_role.ecs_task_role.arn

  container_definitions = jsonencode([
    {
      name      = each.key
      image     = each.value.is_public_img ? each.value.image : "${var.ecr_account_id}.dkr.ecr.${var.aws_region}.amazonaws.com/${each.value.image}:latest"
      essential = true
      portMappings = [
        {
          containerPort = each.value.port
          hostPort      = each.value.port
        }
      ]
      environment = each.value.environment
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.services[each.key].name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = each.key
        }
      }
    }
  ])

  tags = {
    Name = "${var.project}-${var.environment}-${each.key}-task"
  }
}

# ECS Services (Backend Only)
resource "aws_ecs_service" "services" {
  for_each        = { for k, v in local.services : k => v if k != "frontend" }
  name            = "${var.project}-${var.environment}-${each.key}"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.services[each.key].arn
  desired_count   = 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.ecs_tasks.id]
    assign_public_ip = false
  }

  service_registries {
    registry_arn = aws_service_discovery_service.services[each.key].arn
  }

  # Ensure the service discovery and namespace exist before creating service
  depends_on = [
    aws_service_discovery_service.services
  ]

  tags = {
    Name = "${var.project}-${var.environment}-${each.key}-service"
  }
}

# Dedicated ECS Service for Frontend (Managed by AWS CodeDeploy for Blue/Green & Canary)
resource "aws_ecs_service" "frontend" {
  name            = "${var.project}-${var.environment}-frontend"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.services["frontend"].arn
  desired_count   = 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.ecs_tasks.id]
    assign_public_ip = false
  }

  service_registries {
    registry_arn = aws_service_discovery_service.services["frontend"].arn
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.frontend_blue.arn
    container_name   = "frontend"
    container_port   = 8080
  }

  deployment_controller {
    type = "CODE_DEPLOY"
  }

  # Crucial: Ignore changes to task_definition and load_balancer as CodeDeploy will manage them
  lifecycle {
    ignore_changes = [
      task_definition,
      load_balancer
    ]
  }

  # Ensure listeners and service discovery exist before service creation
  depends_on = [
    aws_service_discovery_service.services,
    aws_lb_listener.http,
    aws_lb_listener.http_test
  ]

  tags = {
    Name = "${var.project}-${var.environment}-frontend-service"
  }
}

# CodeDeploy IAM Role
resource "aws_iam_role" "codedeploy" {
  name = "${var.project}-${var.environment}-codedeploy-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "codedeploy.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "${var.project}-${var.environment}-codedeploy-role"
  }
}

resource "aws_iam_role_policy_attachment" "codedeploy" {
  role       = aws_iam_role.codedeploy.name
  policy_arn = "arn:aws:iam::aws:policy/AWSCodeDeployRoleForECS"
}

# CodeDeploy Application
resource "aws_codedeploy_app" "frontend" {
  compute_platform = "ECS"
  name             = "${var.project}-${var.environment}-frontend-codedeploy"
}

# CodeDeploy Deployment Group
resource "aws_codedeploy_deployment_group" "frontend" {
  app_name               = aws_codedeploy_app.frontend.name
  deployment_group_name  = "${var.project}-${var.environment}-frontend-dg"
  service_role_arn       = aws_iam_role.codedeploy.arn
  deployment_config_name = var.frontend_deployment_config

  blue_green_deployment_config {
    deployment_ready_option {
      action_on_timeout = "CONTINUE_DEPLOYMENT"
    }

    terminate_blue_instances_on_deployment_success {
      action                           = "TERMINATE"
      termination_wait_time_in_minutes = 5
    }
  }

  deployment_style {
    deployment_option = "WITH_TRAFFIC_CONTROL"
    deployment_type   = "BLUE_GREEN"
  }

  ecs_service {
    cluster_name = aws_ecs_cluster.main.name
    service_name = aws_ecs_service.frontend.name
  }

  load_balancer_info {
    target_group_pair_info {
      prod_traffic_route {
        listener_arns = [aws_lb_listener.http.arn]
      }

      test_traffic_route {
        listener_arns = [aws_lb_listener.http_test.arn]
      }

      target_group {
        name = aws_lb_target_group.frontend_blue.name
      }

      target_group {
        name = aws_lb_target_group.frontend_green.name
      }
    }
  }
}
