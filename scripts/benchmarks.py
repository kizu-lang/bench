CLASSIC = ("fib", "sieve", "matmul", "collatz", "nbody", "binarytrees")
MEDIUM = ("raytrace", "json_parse", "logagg")
SYSTEMS = (
    "sobel_hist", "quicksort_bsearch", "sha3_keccak", "expr_eval",
    "lz77_codec", "bytecode_vm", "dijkstra_heap", "hashmap_mix",
)
ALL = CLASSIC + MEDIUM + SYSTEMS

if __name__ == "__main__":
    print(" ".join(ALL))
