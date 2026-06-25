# Application Load Balancer for Frontend
resource "aws_lb" "main" {
  name               = "${var.project}-${var.environment}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = aws_subnet.public[*].id

  tags = {
    Name = "${var.project}-${var.environment}-alb"
  }
}

# Target Group (Blue) for frontend service
resource "aws_lb_target_group" "frontend_blue" {
  name        = "${var.project}-${var.environment}-tg-front-blue"
  port        = 8080
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip"

  health_check {
    healthy_threshold   = 3
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 10
    path                = "/_healthz"
    port                = "8080"
    protocol            = "HTTP"
    matcher             = "200"
  }

  tags = {
    Name = "${var.project}-${var.environment}-tg-front-blue"
  }
}

# Target Group (Green) for frontend service
resource "aws_lb_target_group" "frontend_green" {
  name        = "${var.project}-${var.environment}-tg-front-green"
  port        = 8080
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip"

  health_check {
    healthy_threshold   = 3
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 10
    path                = "/_healthz"
    port                = "8080"
    protocol            = "HTTP"
    matcher             = "200"
  }

  tags = {
    Name = "${var.project}-${var.environment}-tg-front-green"
  }
}

# ALB Production Listener on port 80
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.frontend_blue.arn
  }

  lifecycle {
    ignore_changes = [default_action]
  }
}

# ALB Test Listener on port 8080
resource "aws_lb_listener" "http_test" {
  load_balancer_arn = aws_lb.main.arn
  port              = "8080"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.frontend_green.arn
  }

  lifecycle {
    ignore_changes = [default_action]
  }
}
