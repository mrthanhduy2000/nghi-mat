// Sample only the running copy of Nghỉ Mắt for this user. No logs or app control.
// clang -O2 Mac/measure-live.c -o /tmp/nghimat-meter && /tmp/nghimat-meter
#include <libproc.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <time.h>

enum { samples = 15 };
static int compare(const void *a, const void *b) {
  unsigned long long x = *(const unsigned long long *)a, y = *(const unsigned long long *)b;
  return (x > y) - (x < y);
}
// Used by measure-session.sh only. Stop if either process is replaced.
static int session(int app, int worker, int count) {
  unsigned long long appStart = 0, workerStart = 0;
  puts("time,app_bytes,worker_bytes,app_resident,worker_resident");
  for (int i = 0; i < count; ++i) {
    struct rusage_info_v2 a = {0}, w = {0};
    if (proc_pid_rusage(app, RUSAGE_INFO_V2, (rusage_info_t *)&a) ||
        proc_pid_rusage(worker, RUSAGE_INFO_V2, (rusage_info_t *)&w) ||
        !a.ri_phys_footprint || !w.ri_phys_footprint ||
        (i && (appStart != a.ri_proc_start_abstime || workerStart != w.ri_proc_start_abstime))) {
      fprintf(stderr, "Tiến trình đã đổi hoặc không còn số đo.\n");
      return 2;
    }
    appStart = a.ri_proc_start_abstime;
    workerStart = w.ri_proc_start_abstime;
    time_t now = time(NULL);
    char stamp[16];
    strftime(stamp, sizeof stamp, "%T", localtime(&now));
    printf("%s,%llu,%llu,%llu,%llu\n", stamp, a.ri_phys_footprint, w.ri_phys_footprint,
           a.ri_resident_size, w.ri_resident_size);
    fflush(stdout);
    if (i + 1 < count) sleep(1);
  }
  return 0;
}
int main(int argc, char **argv) {
  const char *home = getenv("HOME");
  char path[PATH_MAX], version[32];
  if (!home) return 1;
  int n = snprintf(path, sizeof path, "%s/Library/Application Support/NghiMatMac/ready", home);
  if (n < 0 || (size_t)n >= sizeof path) return 1;
  FILE *ready = fopen(path, "r");
  int pid = 0;
  if (!ready || fscanf(ready, "%31s %d", version, &pid) != 2 || pid <= 0) {
    fprintf(stderr, "Chưa đọc được trạng thái của Nghỉ Mắt.\n");
    return 1;
  }
  fclose(ready);
  if (argc != 1) {
    if (argc != 5 || strcmp(argv[1], "--session")) return 1;
    int worker = atoi(argv[2]), count = atoi(argv[3]);
    if (worker <= 0 || worker == pid || count < 1 || count > 3600 || atoi(argv[4]) != pid) return 1;
    return session(pid, worker, count);
  }
  unsigned long long footprint[samples], start = 0;
  printf("Nghỉ Mắt %s · %d mẫu cách nhau 1 giây\n", version, samples);
  for (int i = 0; i < samples; ++i) {
    struct rusage_info_v2 usage = {0};
    if (proc_pid_rusage(pid, RUSAGE_INFO_V2, (rusage_info_t *)&usage) ||
        !usage.ri_phys_footprint || (i && start != usage.ri_proc_start_abstime)) {
      fprintf(stderr, "Tiến trình đã đổi hoặc macOS không cung cấp số đo.\n");
      return 2;
    }
    start = usage.ri_proc_start_abstime;
    footprint[i] = usage.ri_phys_footprint;
    printf("%02d   %llu bytes\n", i+1, footprint[i]);
    fflush(stdout);
    if (i+1 < samples) sleep(1);
  }
  qsort(footprint, samples, sizeof *footprint, compare);
  printf("Trung vị %.2f MiB · Khoảng %.2f–%.2f MiB\n",
    footprint[samples/2]/1048576., footprint[0]/1048576., footprint[samples-1]/1048576.);
}
