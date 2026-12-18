"Test Competition as an example typical NTI."
module NonTrophicLayers

using EcologicalNetworksDynamics

using EcologicalNetworksDynamics.Tests:
    EN, ST, CS, SL, Option, @test_disp, @bpfails, addfails, @argfails
using Random
using Test

const w, W = SL.Web(:competition)
const i, I = SL.EdgeField(:competition, :intensity)
const f, F = SL.GraphField(:competition_functional_form)
const l, L = SL.GraphField(:competition_layer)

A = [
    0 1 1 0 1
    0 0 0 0 0
    1 0 1 1 0
    0 0 0 0 0
    0 0 0 0 0
]
fw = Foodweb(A)
base = Model(Species("abcde"), fw)

@testset "NonTrophicInteractions module." begin

    @test NontrophicInteractions isa Module
    @test Nti === NontrophicInteractions # Alias.
    @test Nti.Competition isa Module

end

@testset "NTI.Topology components" begin

    @test Nti.Competition.Topology isa Component
    Top = Nti.Competition.Topology

    @test_disp(Top,
        """
        NontrophicInteractions.Competition.Topology \
        (component for $(ST.Network), expandable from:
          Matrix: boolean matrix of competition links,
          Adjacency: adjacency list of competition links,
          Random: random model,
        )\
        """
    )

    # One extra blueprint.
    @test Top.Random <: Blueprint
    @test fieldnames(Top.Random) == (:L, :C, :symmetry)
    @test fieldtypes(Top.Random) == (Option{Int64}, Option{Float64}, Bool)

    # Potential links for the layer have been brought by the foodweb
    # but they are only lazily calculated when needed.
    @test !haskey(ST.network(base).webs, :potential_competition)
    @test base.potential_competition.mask == [
        0 0 0 0 0
        0 0 0 1 1
        0 0 0 0 0
        0 1 0 0 1
        0 1 0 1 0
    ]
    @test haskey(ST.network(base).webs, :potential_competition)

    #---------------------------------------------------------------------------------------
    # Construct.

    bp = Top.Random(; L = 6) # (see detailed test in the multiplex test file)
    @test bp == Top(; L = 6) # Implicit constructor.

    notboth = "Cannot specify both connectance and number of links for drawing random links.\n\
               Received both L (6) and C (8.0)."
    fraction = "Value must belong to [0, 1]."
    even = "The desired number of links in a symmetric context should be even."
    neither = "Neither connectance (C) or number of links (L) \
               has been specified for drawing random links."
    for Cst in [Top.Random, Top]
        @bpfails(Cst(; L = 6, C = 8), Top.Random, :construct, (w, :noval, :uwhole, notboth))
        @bpfails(Cst(; C = 1.5), Top.Random, :construct, (w, 1.5, (:u, :C), fraction))
        @bpfails(Cst(; sym = true, L = 5), Top.Random, :construct, (w, 5, (:u, :L), even))
        @test Cst(; sym = false, L = 5).L == 5 # (although *that* is okay)
    end
    @bpfails(Top.Random(;), Top.Random, :construct, (w, :noval, :uwhole, neither))
    @argfails(Top(), "No argument provided.")


    #---------------------------------------------------------------------------------------
    # Early check (all available).

    bp.C = 8
    addfails.@check(base + bp, [], (Top.Random, :early, (w, :noval, :uwhole, notboth)))

    bp.L, bp.C = (nothing, -5)
    addfails.@check(base + bp, [], (Top.Random, :early, (w, -5.0, (:u, :C), fraction)))

    bp.L, bp.C = (5, nothing)
    addfails.@check(base + bp, [], (Top.Random, :early, (w, 5, (:u, :L), even)))

    bp.L, bp.C = (nothing, nothing)
    addfails.@check(base + bp, [], (Top.Random, :early, (w, :noval, :uwhole, neither)))

    #---------------------------------------------------------------------------------------
    # Late check.

    # Additional checks that topology matches potential links for regular blueprints.
    err = (w, true, (:m, ((:3, :c), (2, :b))), "Not a potential competition link.")
    addfails.@check(base + Top([
        0 0 0 0 0
        0 0 0 1 0
        0 1 0 0 0
        0 1 0 0 0
        0 0 0 0 0
    ]), [], (Top.Matrix, :late, err))
    addfails.@check(base + Top([(:c, :d) => :b, :b => :d]), [], (Top.Adjacency, :late, err))

    bp.L = 8
    addfails.@check(base + bp, [],
        (Top.Random, :late,
            (w, 8, (:u, :L), "There are only 6 potential links. Cannot ask for more.")))

    #---------------------------------------------------------------------------------------
    # Expand.

    Random.seed!(12)
    m = base + Top(; L = 2)
    @test m.competition.mask == [
        0 0 0 0 0
        0 0 0 0 1
        0 0 0 0 0
        0 0 0 0 0
        0 1 0 0 0
    ]
    m = base + Top(; L = 4) # Draw links by symmetric pairs.
    @test m.competition.mask == [
        0 0 0 0 0
        0 0 0 1 0
        0 0 0 0 0
        0 1 0 0 1
        0 0 0 1 0
    ]
    m = base + Top(; L = 3, sym = false) # Or assymetrically.
    @test m.competition.mask == [
        0 0 0 0 0
        0 0 0 1 0
        0 0 0 0 0
        0 0 0 0 1
        0 1 0 0 0
    ]

end

@testset "NTI.Intensity components." begin

    # A regular intensity component with all typical blueprints on it.
    @test Nti.Competition.Intensity isa Component
    Ity = Nti.Competition.Intensity
    @test fieldnames(typeof(Ity)) == (:Raw, :Matrix, :Adjacency, :Flat)
    @test fieldnames(Ity.Flat) == (:gamma,)
    @test fieldtypes(Ity.Flat) == (Float64,)
    @bpfails(Ity(-2), Ity.Flat, :construct, (i, -2.0, :uwhole, "Value cannot be negative."))
    addfails.@missing(Model(Ity.Flat(2)),
        Nti.Competition.Topology, Ity, [Ity.Flat], nothing)

end

@testset "NTI.FunctionalForm components." begin

    @test Nti.Competition.FunctionalForm isa Component
    Ff = Nti.Competition.FunctionalForm
    @test_disp(Ff,
        """
        NontrophicInteractions.Competition.FunctionalForm \
        (component for $(ST.Network), expandable from:
          Raw: function(gamma, dgamma) -> effect,
        )\
        """)
    @test fieldnames(typeof(Ff)) == (:Raw,)
    @test fieldnames(Ff.Raw) == (:fn,)
    @test fieldtypes(Ff.Raw) == (Function,)
    @bpfails(
        Ff(sqrt),
        Ff.Raw,
        :construct,
        (f, sqrt, :uwhole,
            "Function cannot be called as #sqrt(Float64, Float64).")
    )

end

@testset "NTI.Layer component." begin

    @test Nti.Competition.Layer isa Component
    Lr = Nti.Competition.Layer
    @test_disp(Lr,
        """
        NontrophicInteractions.Competition.Layer \
        (component for $(ST.Network), expandable from:
          Raw: no particular data (marker component),
        )\
        """)
    @test fieldnames(Lr.Raw) == ()

    bp = Lr.Raw()
    @test bp == Lr()

    # This brings nothing, but marks the presence
    # of all the components required for the NTI.
    m = base
    addfails.@missing(m + bp, Nti.Competition.Topology, Lr, [Lr.Raw], nothing)

    m += Nti.Competition.Topology(; L = 2)
    addfails.@missing(m + bp, Nti.Competition.Intensity, Lr, [Lr.Raw], nothing)

    m += Nti.Competition.Intensity(5)
    addfails.@missing(m + bp, Nti.Competition.FunctionalForm, Lr, [Lr.Raw], nothing)

    m += Nti.Competition.FunctionalForm((x, dx) -> x + dx)
    m += bp
    @test has_component(m, Lr)

end

@testset "NTI.Pack." begin

    @test Nti.Competition.Pack <: CS.BlueprintPack
    Pk = Nti.Competition.Pack
    @test_disp(Pk,
        """
        $Pk:
          .topology: NontrophicInteractions.Competition.Topology
          .intensity: NontrophicInteractions.Competition.Intensity
          .functional_form: NontrophicInteractions.Competition.FunctionalForm
          .layer: NontrophicInteractions.Competition.Layer\
        """)

    # Not all inputs required, because there are defaults to ease things up.
    pk = Pk(; topology = (; L = 2))
    @test pk.topology == Nti.Competition.Topology.Random(; L = 2)
    @test pk.intensity == Nti.Competition.Intensity.Flat(1)
    @test pk.functional_form.fn === Nti.Competition.default.functional_form
    @test pk.layer == Nti.Competition.Layer()

    Random.seed!(12)
    m = base + pk
    @test has_component(m, Nti.Competition.Layer) # And therefore all others.

end

end
