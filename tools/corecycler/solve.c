// One pinned, single-threaded, double-precision workload for the Suez core cycler.
#define _GNU_SOURCE
#include <errno.h>
#include <math.h>
#include <sched.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

enum { MAX_N = 128 };
static double matrix[MAX_N][MAX_N], original[MAX_N][MAX_N];
static double expected[MAX_N], rhs[MAX_N], work[MAX_N];
static uint32_t rng;

static uint32_t next_value(void) {
    rng ^= rng << 13;
    rng ^= rng >> 17;
    rng ^= rng << 5;
    return rng;
}

static double now(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec * 1e-9;
}

// Strict diagonal dominance keeps the solve well conditioned without pivoting.
// Integer inputs and expected solution make the original RHS exact in binary64.
static int solve(int n, double *max_error, double *max_residual) {
    for (int j = 0; j < n; j++)
        expected[j] = (int)(next_value() % 31) - 15;
    for (int i = 0; i < n; i++) {
        double diagonal = 1, b = 0;
        for (int j = 0; j < n; j++) {
            int value = i == j ? 0 : (int)(next_value() % 31) - 15;
            matrix[i][j] = original[i][j] = value;
            diagonal += abs(value);
            b += value * expected[j];
        }
        matrix[i][i] = original[i][i] = diagonal;
        rhs[i] = work[i] = b + diagonal * expected[i];
    }
    for (int k = 0; k < n - 1; k++)
        for (int i = k + 1; i < n; i++) {
            double f = matrix[i][k] / matrix[k][k];
            for (int j = k + 1; j < n; j++)
                matrix[i][j] -= f * matrix[k][j];
            work[i] -= f * work[k];
        }
    for (int i = n - 1; i >= 0; i--) {
        for (int j = i + 1; j < n; j++)
            work[i] -= matrix[i][j] * work[j];
        work[i] /= matrix[i][i];
    }
    for (int i = 0; i < n; i++) {
        double r = -rhs[i], scale = fabs(rhs[i]) + 1;
        for (int j = 0; j < n; j++) {
            r += original[i][j] * work[j];
            scale += fabs(original[i][j] * expected[j]);
        }
        double error = fabs(work[i] - expected[i]), residual = fabs(r) / scale;
        if (!(error <= 1e-9 && residual <= 1e-12)) {
            printf("MATH_FAIL row=%d expected=%.17g actual=%.17g residual=%.17g\n",
                   i, expected[i], work[i], residual);
            return 1;
        }
        *max_error = fmax(*max_error, error);
        *max_residual = fmax(*max_residual, residual);
    }
    return 0;
}

// Capture the driver's first readable state after a mismatch. A second clock
// read detects transitions during the voltage read. Values are per cluster.
static void sample_opp(int cpu, const char *filename) {
    char path[160], line[128];
    const char *cluster = cpu < 2 ? "LITTLE" : "BIG";
    int khz = -1, after = -1, mv = -1;
    snprintf(path, sizeof(path), "/proc/cpufreq/MT_CPU_DVFS_%s/cpufreq_freq", cluster);
    FILE *freq = fopen(path, "r");
    if (freq) {
        if (fscanf(freq, "%d", &khz) != 1) khz = -1;
        snprintf(path, sizeof(path), "/proc/cpufreq/MT_CPU_DVFS_%s/cpufreq_opp_voltage", cluster);
        FILE *rail = fopen(path, "r");
        if (rail) {
            if (fgets(line, sizeof(line), rail)) sscanf(line, "# live_vproc_mv=%d", &mv);
            fclose(rail);
        }
        rewind(freq);
        if (fscanf(freq, "%d", &after) != 1) after = -1;
        fclose(freq);
    }
    FILE *out = fopen(filename, "w");
    if (out) {
        fprintf(out, "%d %d %d %d\n", khz, mv, after, sched_getcpu());
        fclose(out);
    }
}

static int save_values(const char *name, const double *data, int n) {
    FILE *out = fopen(name, "wb");
    if (!out) return -1;
    int failed = fwrite(data, sizeof(double), n, out) != (size_t)n;
    return fclose(out) || failed ? -1 : 0;
}

static void capture(int cpu, unsigned seed, unsigned count, int n) {
    sample_opp(cpu, "failure.opp");
    // Only the leading n columns of each MAX_N-wide row belong to the case.
    FILE *mat = fopen("matrix.f64", "wb");
    if (!mat) { perror("matrix snapshot"); return; }
    int ok = 1;
    for (int i = 0; i < n; i++)
        if (fwrite(original[i], sizeof(double), n, mat) != (size_t)n) ok = 0;
    if (fclose(mat) || !ok || save_values("rhs.f64", rhs, n) ||
        save_values("expected.f64", expected, n) || save_values("solution.f64", work, n)) {
        perror("failure snapshot"); return;
    }
    FILE *meta = fopen("case.txt", "w");
    if (!meta) { perror("case metadata"); return; }
    fprintf(meta, "%d %u %u %d\n", cpu, seed, count, n);
    fclose(meta);
}

int main(int argc, char **argv) {
    int replay = argc == 6 && strcmp(argv[5], "--replay") == 0;
    if (argc != 5 && !replay) return 2;
    int cpu = atoi(argv[1]), level = atoi(argv[2]), seconds = atoi(argv[3]);
    unsigned seed = strtoul(argv[4], NULL, 10);
    if (cpu < 0 || cpu > 3 || level < 0 || level > 2 || seconds < 1 || !seed) return 2;
    setvbuf(stdout, NULL, _IOLBF, 0);
    cpu_set_t mask;
    CPU_ZERO(&mask);
    CPU_SET(cpu, &mask);
    if (sched_setaffinity(0, sizeof(mask), &mask)) { perror("sched_setaffinity"); return 3; }
    const int sizes[] = {32, 80, 128};
    const double duties[] = {0.1, 0.5, 1.0};
    rng = seed;
    unsigned count = 0;
    double error = 0, residual = 0, end = now() + seconds;
    while (now() < end) {
        double start = now();
        do {
            uint32_t case_seed = rng;
            if (sched_getcpu() != cpu) { puts("AFFINITY_LOST"); return 3; }
            if (replay) sample_opp(cpu, "before.opp");
            if (solve(sizes[level], &error, &residual)) {
                capture(cpu, case_seed, count, sizes[level]);
                printf("cpu=%d seed=%u solve=%u matrix=%d\n", cpu, case_seed, count, sizes[level]);
                return 4;
            }
            if (replay) {
                sample_opp(cpu, "after.opp");
                if (sched_getcpu() != cpu) return 3;
                puts("REPLAY_MATH_PASS");
                return 0;
            }
            count++;
        } while (now() < fmin(end, start + 0.25 * duties[level]));
        double remaining = fmin(end, start + 0.25) - now();
        if (level != 2 && remaining > 0) usleep((useconds_t)(remaining * 1000000));
    }
    printf("MATH_PASS cpu=%d seed=%u solves=%u max_abs_error=%.3g max_scaled_residual=%.3g\n",
           cpu, seed, count, error, residual);
    return 0;
}
