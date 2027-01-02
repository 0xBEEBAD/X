# Python runtime loop workload: same arithmetic without a per-iteration user call.
def run(n):
    total = 0
    for i in range(n):
        total = total + i * 3 + i % 7
    return total

print(run(100000))
