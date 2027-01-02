# Branching, truthiness, strings and a while loop on the X Python runtime.
total = 0
i = 1
while i <= 10:
    if i % 2 == 0:
        total = total + i
    else:
        total = total + 100
    i = i + 1
print("total", total)
if 0:
    print("no")
elif "":
    print("no")
elif None:
    print("no")
else:
    print("line1\nline2")
print(True, False, None)
