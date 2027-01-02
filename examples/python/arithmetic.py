# Arbitrary-precision integers and Python floor division on the X Python runtime.
big = 10**30 + 1
print(big)
print((big * 3) // 7, (big * 3) % 7)
print(-7 // 3, -7 % 3, 7 // -3, 7 % -3)
print(2**100)
