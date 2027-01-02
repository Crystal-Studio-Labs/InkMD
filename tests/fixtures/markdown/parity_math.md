# Parity Math Fixture

Inline equations: Euler's identity $e^{i\pi} + 1 = 0$, quadratic formula $x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}$, and set membership $\forall x \in \mathbb{R}, x^2 \ge 0$.

Currency non-math check: The notebook costs $5 and the pen costs $10, while escaped \$x+1\$ stays literal.

## Matrices

$$
A = \begin{bmatrix}
1 & 2 & 3 \\
4 & 5 & 6 \\
7 & 8 & 9
\end{bmatrix}, \quad
B = \begin{pmatrix}
\cos\theta & -\sin\theta \\
\sin\theta & \cos\theta
\end{pmatrix}
$$

## Cases

$$
f(x) = \begin{cases}
x^2 & \text{if } x \ge 0 \\
-x & \text{if } x < 0
\end{cases}
$$

## Aligned Equations

$$
\begin{aligned}
\nabla \cdot \mathbf{E} &= \frac{\rho}{\varepsilon_0} \\
\nabla \cdot \mathbf{B} &= 0 \\
\nabla \times \mathbf{E} &= -\frac{\partial \mathbf{B}}{\partial t}
\end{aligned}
$$

## Gather & Numbered Equation

$$
\begin{gather}
a^2 + b^2 = c^2 \\
E = mc^2
\end{gather}
$$

$$
\begin{equation}
\boxed{\int_{-\infty}^{\infty} e^{-x^2}\,dx = \sqrt{\pi}}
\end{equation}
$$

## Modular Arithmetic & Long Loss Function

$$
a \equiv b \pmod{n}
$$

$$
\mathcal{L}(\theta) = -\frac{1}{N} \sum_{i=1}^{N} \left[ y_i \log \hat{y}_i + (1 - y_i) \log(1 - \hat{y}_i) \right] + \frac{\lambda}{2} \|\theta\|_2^2
$$
