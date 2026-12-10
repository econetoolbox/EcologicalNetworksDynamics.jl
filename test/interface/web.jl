"Test all aspects of typical Web component, using foodweb as an example."
module WebTest

using EcologicalNetworksDynamics
using SparseArrays

using EcologicalNetworksDynamics.Tests:
    @test_repr, @test_disp, @test_err, @bpfails, @checkfails, addfails, @propfails,
    @viewfails, @immutfails
using EcologicalNetworksDynamics.Interface: EN, SL, ST, CS, IT, Views, SparseMatrix
using OrderedCollections
using Test

const s, S = SL.Web(:trophic)
const Tr = CS.@PropertySpace(trophic, ST.Network)
const View = Views.EdgeMaskView{s}

@testset "Web components: blueprints" begin

    @test Foodweb isa Component
    @test_disp(Foodweb,
        """
        Foodweb (component for $(ST.Network), expandable from:
          Matrix: boolean matrix of foodweb links,
          Adjacency: adjacency list of foodweb links,
        )\
        """)

    # ======================================================================================
    # From a matrix.

    A = sparse(Bool[
        0 0 1
        1 0 1
        0 0 0
    ])

    #---------------------------------------------------------------------------------------
    # Construct.

    # Various input types.
    bp = Foodweb.Matrix(A)
    @test bp.A isa SparseMatrix{Bool}
    @test bp == Foodweb.Matrix(collect(A))
    @test bp == Foodweb.Matrix(Int.(A))
    @test bp == Foodweb.Matrix(BitMatrix(A))
    # Implicit constructor.
    @test bp == Foodweb(A)
    @test bp == Foodweb(collect(A))
    @test bp == Foodweb(Int.(A))
    @test bp == Foodweb(BitMatrix(A))
    @test bp == Foodweb(sparse(A))
    @test bp == Foodweb(sparse(Int.(A)))
    @test bp == Foodweb(sparse(BitMatrix(A)))
    @test_repr(bp, "<Foodweb>:Matrix(A: 3×3:3 (true))")
    @test_disp(
        bp,
        """
        blueprint for <Foodweb>: Matrix {
          A: 3×3 sparse matrix with 3 values (true),
        }\
        """,
    )

    # Alias.
    input = sparse(A)
    bp = Foodweb(input)
    @test bp.A === input

    @bpfails(Foodweb.Matrix(:a),
        Foodweb.Matrix, :construct,
        (s, :a, :uwhole,
            "Cannot convert to `$(IT.SparseMatrix{Bool})`:\n\
             Would not convert to a sparse structure when the input has no `size`."))

    #---------------------------------------------------------------------------------------
    # Early check.

    @bpfails(Foodweb(zeros(Bool, 2, 3)),
        Foodweb.Matrix, :construct,
        (s, spzeros(Bool, 2, 3), :uwhole,
            "The adjacency matrix of size (2, 3) is not squared."))

    bp.A = zeros(Bool, 4, 5)
    addfails.@check(Model(bp), [],
        (Foodweb.Matrix, :early,
            (s, spzeros(Bool, 4, 5), :uwhole,
                "The adjacency matrix of size (4, 5) is not squared.")))

    #---------------------------------------------------------------------------------------
    # Late check.

    m = Model(Species(3), TrophicType(:producer))
    addfails.@check(m + Foodweb(zeros(Bool, 2, 2)), [],
        (Foodweb.Matrix, :late,
            (s, spzeros(Bool, 2, 2), :mwhole,
                "There are 3 :species nodes but the provided matrix is of size (2, 2).")))
    @test_err(m + Foodweb(zeros(Bool, 2, 2)), # First time with a :late error.
        """
        Blueprint cannot expand against current system value:
        While verifying blueprint against model:
        In the provided input targetting edge values for <trophic>:
        There are 3 :species nodes but the provided matrix is of size (2, 2).
        Received: sparse(Int64[], Int64[], Bool[], 2, 2)  ::$(SparseMatrix{Bool})
        Not all blueprints have been expanded.
        This means that the system consistency is still guaranteed, \
        but some components have not been added.
        in Foodweb.Matrix\
        """)

    #---------------------------------------------------------------------------------------
    # Expand, implying underlying class.

    bp = Foodweb(A)
    m = Model(bp)
    @test has_component(m, Foodweb)
    @test has_component(m, Species)
    @test_disp(m,
        """
        Model (alias for $Model) with 3 components:
          - Species: 3 (:s1, :s2, :s3)
          - TrophicType: [:consumer, :consumer, :producer]
          - Foodweb: 3 links, 1 bottom, 2 predating, 2 preyed, 1 top.\
        """)

    # ======================================================================================
    # From an adjacency list.

    #---------------------------------------------------------------------------------------
    # Construct.

    A = [:a => (:b, :c), (:b, :d) => :e] # Using labels.
    Ai = [6 => (4, 2), (4, 1) => 3] # Using indices (with a different topology).

    bp = Foodweb.Adjacency(A)
    bpi = Foodweb.Adjacency(Ai)
    @test bp.A isa OrderedDict{Symbol,OrderedSet{Symbol}}
    @test bpi.A isa OrderedDict{Int,OrderedSet{Int}}
    @test bp == Foodweb.Adjacency(['a' => ["b", "c"], ['b', :d] => "e"])
    @test bpi == Foodweb.Adjacency(Iterators.map(identity, [6 => [4, 2], ([4, 1], 3)]))
    # Implicit constructor.
    @test bp == Foodweb(A)
    @test bpi == Foodweb(Ai)
    @test bp == Foodweb(['a' => ["b", "c"], ['b', :d] => "e"])
    @test bpi == Foodweb(Iterators.map(identity, [6 => [4, 2], ([4, 1], 3)]))
    @test_repr(bp, "<Foodweb>:Adjacency(A: {a: {b, c}, b: {e}, d: {e}})")
    @test_repr(bpi, "<Foodweb>:Adjacency(A: {6: {4, 2}, 4: {3}, 1: {3}})")
    @test_disp(bp,
        """
        blueprint for <Foodweb>: Adjacency {
          A: {
            a -> { b, c },
            b -> { e },
            d -> { e },
          },
        }\
        """)
    @test_disp(bpi,
        """
        blueprint for <Foodweb>: Adjacency {
          A: {
            6 -> { 4, 2 },
            4 -> { 3 },
            1 -> { 3 },
          },
        }\
        """)

    # Alias.
    for input in (bp.A, bpi.A)
        bp = Foodweb(input)
        @test bp.A === input
    end

    # All list parsing errors are reported here.
    @bpfails(Foodweb.Adjacency(:a),
        Foodweb.Adjacency, :construct,
        (s, :a, :uwhole, "Input for binary adjacency map needs to be iterable."))
    @test_err(Foodweb.Adjacency(:a), # First test with :list.
        """
        While constructing blueprint Foodweb.Adjacency:
        In the provided input for <trophic>:
        Input for binary adjacency map needs to be iterable.
        Received: :a  ::Symbol\
        """)

    #---------------------------------------------------------------------------------------
    # Late check.

    addfails.@check(Model(Species("axy"), TrophicType(:producer), Foodweb(A)), [],
        (Foodweb.Adjacency, :late,
            (s, :b, (:u, [1, :right, 1]), "Not a target label among :species.")))
    addfails.@check(Model(Species("xyz"), TrophicType(:producer), Foodweb(Ai)), [],
        (Foodweb.Adjacency, :late,
            (s, 6, (:u, [1, :left]), "Not a valid source :species index among 3 nodes."),
        ))

    # First time with path-within-list.
    @test_err(Model(Species("axy"), TrophicType(:producer), Foodweb(A)),
        """
        Blueprint cannot expand against current system value:
        While verifying blueprint against model:
        In the provided input at [1][right][1] for <trophic>:
        Not a target label among :species.
        Received: :b  ::Symbol
        Not all blueprints have been expanded.
        This means that the system consistency is still guaranteed, \
        but some components have not been added.
        in Foodweb.Adjacency\
        """)

    #---------------------------------------------------------------------------------------
    # Expand, implying underlying class.

    m = Model(Foodweb(A))
    @test has_component(m, Foodweb)
    @test has_component(m, Species)
    @test m.species.names == [:a, :b, :c, :e, :d]
    # TODO: the ordering obtained above is unexpected: fix.
    # This is because in general `(a, b) => c` gets parsed as `a => c, b => c`
    # thus reverting the order.
    # The fix would be that the parsing should also produce an ordered list of labels
    # but there is nowhere to store that list within the blueprint yet. (Re)Consider?

    m = Model(Foodweb(Ai))
    @test has_component(m, Foodweb)
    @test has_component(m, Species)
    @test m.species.names == [:s1, :s2, :s3, :s4, :s5, :s6]

    # ======================================================================================
    # Generic construct failure.

    input = [1 => 2 0 1]
    @checkfails(Foodweb(input), s, input, :uwhole,
        """
        Cannot convert input to either:
          - $(IT.SparseMatrix{Bool})
          - $(IT.BinAdjacency)
        (see attempts down the stacktrace)\
        """)

end

@testset "Web components: properties" begin

    @propfails(Model().trophic.matrix,
        Tr, :matrix, "Component <Foodweb> is required to read this property.")

    m = Model(Species("abcde"), Foodweb([:a => (:b, :c), (:b, :d) => (:c, :e)]))

    # Number of edges in the web.
    @test m.trophic.n_links == m.trophic.n_edges == 6
    # Topology as a matrix.
    @test m.trophic.matrix == m.trophic.mask ==
          [
              0 1 1 0 0
              0 0 1 0 1
              0 0 0 0 0
              0 0 1 0 1
              0 0 0 0 0
          ]

    # Types.
    @test m.trophic.n_links isa Int
    @test m.trophic.n_edges isa Int
    @test m.trophic.matrix isa Views.EdgeMaskView{s}
    @test m.trophic.mask isa Views.EdgeMaskView{s}

    # Edges iterators.
    c = collect
    mc(it) = map(((src, sub),) -> (src, collect(sub)), it)

    # Flat:
    @test c(m.trophic.iter.edges) == c(m.trophic.iter.label.edges) ==
          [(:a, :b), (:a, :c), (:b, :c), (:d, :c), (:b, :e), (:d, :e)]
    #       1         2         3         4         5         6
    # Nested, forward (source-first).
    @test mc(m.trophic.iter.forward) == mc(m.trophic.iter.label.forward) ==
          [
              (:a, [(:b, 1), (:c, 2)]),
              (:b, [(:c, 3), (:e, 5)]),
              (:c, []),
              (:d, [(:c, 4), (:e, 6)]),
              (:e, []),
          ]
    # Nested, backward (target-first).
    @test mc(m.trophic.iter.backward) == mc(m.trophic.iter.label.backward) ==
          [
              (:a, []),
              (:b, [(:a, 1)]),
              (:c, [(:a, 2), (:b, 3), (:d, 4)]),
              (:d, []),
              (:e, [(:b, 5), (:d, 6)]),
          ]
    # Transposed variant.
    @test c(m.trophic.iter.edges_transposed) == c(m.trophic.iter.label.edges_transposed) ==
          [(:a, :b), (:a, :c), (:b, :c), (:b, :e), (:d, :c), (:d, :e)]
    # Skip variants.
    @test mc(m.trophic.iter.forward_skip) == mc(m.trophic.iter.label.forward_skip) ==
          [
              (:a, [(:b, 1), (:c, 2)]),
              (:b, [(:c, 3), (:e, 5)]),
              (:d, [(:c, 4), (:e, 6)]),
          ]
    @test mc(m.trophic.iter.backward_skip) == mc(m.trophic.iter.label.backward_skip) ==
          [
              (:b, [(:a, 1)]),
              (:c, [(:a, 2), (:b, 3), (:d, 4)]),
              (:e, [(:b, 5), (:d, 6)]),
          ]

    # Index versions.                        1       2       3       4       5       6
    @test c(m.trophic.iter.index.edges) == [(1, 2), (1, 3), (2, 3), (4, 3), (2, 5), (4, 5)]
    @test mc(m.trophic.iter.index.forward) == [
        (1, [(2, 1), (3, 2)]),
        (2, [(3, 3), (5, 5)]),
        (3, []),
        (4, [(3, 4), (5, 6)]),
        (5, []),
    ]
    @test mc(m.trophic.iter.index.backward) == [
        (1, []),
        (2, [(1, 1)]),
        (3, [(1, 2), (2, 3), (4, 4)]),
        (4, []),
        (5, [(2, 5), (4, 6)]),
    ]
    @test c(m.trophic.iter.index.edges_transposed) ==
          [(1, 2), (1, 3), (2, 3), (2, 5), (4, 3), (4, 5)]
    @test mc(m.trophic.iter.index.forward_skip) == [
        (1, [(2, 1), (3, 2)]),
        (2, [(3, 3), (5, 5)]),
        (4, [(3, 4), (5, 6)]),
    ]
    @test mc(m.trophic.iter.index.backward_skip) == [
        (2, [(1, 1)]),
        (3, [(1, 2), (2, 3), (4, 4)]),
        (5, [(2, 5), (4, 6)]),
    ]

end

@testset "Web components: mask view" begin

    bp = Foodweb([:a => (:b, :c), (:b, :d) => (:c, :e)])
    m = Model(Species("abcde"), bp)
    v = m.trophic.mask

    @test v isa View
    @test_repr(v, "<trophic>(5×5: 6 edges)")
    @test_disp(v,
        """
        EdgesMaskView<trophic>{Bool} (5×5: 6 edges)
         · 1 1 · ·
         · · 1 · 1
         · · · · ·
         · · 1 · 1
         · · · · ·\
        """
    )

    # The view has some basic matrix-like interface.
    A = sparse([
        0 1 1 0 0
        0 0 1 0 1
        0 0 0 0 0
        0 0 1 0 1
        0 0 0 0 0
    ])

    # The view may be extracted into a regular sparse matrix.
    e = extract(v)
    @test e isa SparseMatrix{Bool}
    @test e == v == A

    # Either index with integers or labels, also converted data input.
    @test v[1, 1] == false
    @test v[0x1, 0x2] == true
    @test v[:a, :c] == true
    @test v['a', "d"] == false
    @test v[1, :b] == true
    @test v[:b, 1] == false

    # Natural interface inherited from AbstractArray.
    @test v isa AbstractSparseMatrix{Bool}
    @test nnz(v) == 6
    nz = nonzeros(v)
    @test nz isa Vector{Bool}
    @test nz == ones(6)
    sim = similar(v)
    @test sim isa SparseMatrix{Bool}
    @test sim == spzeros(Bool, (5, 5))
    @test findnz(v) == findnz(A)
    @test v[1, end] == false
    a = v[2, 3:5]
    b = v[1:(end-1), 3]
    c = v[2:3, ((end-1):end)]
    @test a isa Vector{Bool} # TODO: have them be sparse?
    @test b isa Vector{Bool} #       This is difficult because julia cannot automatically
    @test c isa Matrix{Bool} #       pick a specific parse storage from abstract impl.
    @test a == [1, 0, 1] #           So I am afraid it would require whole surface coverage.
    @test b == [1, 1, 0, 1]
    @test c == [0 1; 0 0]
    mask = Bool[
        0 1 0 0 0
        0 0 1 0 1
        0 1 1 1 0
        0 0 1 0 0
        0 0 0 0 1
    ]
    @test v[mask] isa Vector{Bool}
    @test v[mask] == v[sparse(mask)] == [1, 0, 1, 0, 1, 0, 1, 0]
    @test v == collect(v) == [i for i in v] == A
    # TODO: feature `v[:a, [:b, :c]]` etc.? Dispatch nightmare though. Worth it?

    # /!\ These (1D col-major) are (now) supported then. TODO: forbid? (=Fight julia again?)
    @test length(v) == 25
    @test v[1] == false
    @test v[6] == true
    @test v[[3, 6, 9, 12, 15]] == [0, 1, 0, 1, 0]

    a, b = SL.sides(s)
    @viewfails(v[-5, 2], (a, -5, :uwhole, "There are 5 nodes in this class."))
    @viewfails(v[6, 7], (a, 6, :uwhole, "There are 5 nodes in this class."))
    @viewfails(v[5, 7], (b, 7, :uwhole, "There are 5 nodes in this class."))
    @viewfails(v[:x, 3], (a, :x, :uwhole, "No node in this class is labeled :x."))
    @viewfails(v[3, :y], (b, :y, :uwhole, "No node in this class is labeled :y."))
    @viewfails(v[end+1, 2], (a, 6, :uwhole, "There are 5 nodes in this class."))

    @test_err(v[5, 7], # TODO: improve on this report again leveraging `uref` (left :whole).
        """
        Cannot index into <species> with [7]:
        There are 5 nodes in this class.\
        """)

    @test_err(v[], "BoundsError: attempt to access 5×5 $View at index []")
    @test_err(v[1, 2, 3], "BoundsError: attempt to access 5×5 $View at index [1, 2, 3]")
    @test_err(v[true, false], "ArgumentError: invalid index: true of type Bool")
    @test_err(v[(1, 2)], "ArgumentError: invalid index: (1, 2) of type Tuple{$Int, $Int}")
    @test_err(v[0x8000000000000000, 2], "InexactError: convert($Int, 0x8000000000000000)")
    @test_err(v[2, (end-1):(end+1)],
        "BoundsError: attempt to access 5×5 $View at index [2, 4:6]")
    @test_err(v[Bool[0 1 0]],
        "BoundsError: attempt to access 5×5 $View at index [1×3 Matrix{Bool}]")

    # Immutable, prior to any indexing guard.
    @immutfails((v[1, 1] = true), View)
    @immutfails((v[:a, :b] = false), View)
    @immutfails((v[1:2, 2:end] = false), View)
    @immutfails((v[] = true), View)
    @immutfails((v[1, 2, 3] = true), View)
    @immutfails((v[nothing] = true), View)
    @immutfails((v[nothing, 1] = true), View)
    @immutfails((v[1, nothing] = true), View)

    # Although the *blueprint* can be mutated.
    @test Model(Species("abcde"), bp).trophic.mask[:a, :d] == false
    push!(bp.A[:a], :d)
    @test Model(Species("abcde"), bp).trophic.mask[:a, :d] == true

end

@testset "Web components: expansion semantics" begin

    # Same matrix.
    @test Model(Foodweb([0; 1;; 0; 0])).trophic.matrix == [0; 1;; 0; 0]

    # Matrix ordering matches the parsed nodes ordering.
    md = Model(Foodweb([:a => :b]))
    @test md.species.names == [:a, :b]
    @test md.trophic.matrix == [
        0 1
        0 0
    ]
    md = Model(Foodweb([2 => 1]))
    @test md.species.names == [:s1, :s2]
    @test md.trophic.matrix == [
        0 0
        1 0
    ]


    # Missing nodes are interpolated as isolated.
    @test Model(Foodweb([1 => 4])).trophic.matrix == [
        0 0 0 1
        0 0 0 0
        0 0 0 0
        0 0 0 0
    ]

end

end
