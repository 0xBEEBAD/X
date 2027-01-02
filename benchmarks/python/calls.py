# Python runtime call workload: per-iteration user-defined function call.
def mix(a, b):
    return a * 3 + b

def run(n):
    total = 0
    for i in range(n):
        total = total + mix(i, i % 7)
    return total

print(run(100000))
