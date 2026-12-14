"Test Competition as an example typical NTI."
module NonTrophicLayers

using EcologicalNetworksDynamics

using EcologicalNetworksDynamics.Tests:
    EN, ST, SL, Option, @test_disp, @bpfails, addfails, @argfails
using Test

const s, S = SL.Web(:competition)

@testset "NonTrophicInteractions module." begin

    @test NontrophicInteractions isa Module
    @test Nti === NontrophicInteractions # Alias.
    @test Nti.Competition isa Module

end

@testset "NTI Topology components" begin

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

    A = [
        0 1 1 0
        0 0 0 0
        1 0 1 1
        0 0 0 0
    ]
    fw = Foodweb(A)
    base = Model(Species("abcd"), fw)

    #---------------------------------------------------------------------------------------
    # Construct.

    bp = Top.Random(; L = 5) # (see detailed test in the multiplex test file)
    @test bp == Top(; L = 5) # Implicit constructor.

    for Cst in [Top.Random, Top]
        notboth = "Cannot specify both connectance and number of links for drawing random links.\n\
                 Received both L (5) and C (8.0)."
        @bpfails(Cst(; L = 5, C = 8),
            Top.Random, :construct, (s, :noval, :uwhole, notboth))
    end
    @bpfails(Top.Random(;),
        Top.Random, :construct,
        (s, :noval, :uwhole,
            "Neither connectance (C) or number of links (L) \
            has been specified for drawing random links."))
    @argfails(Top(), "No argument provided.")

    #---------------------------------------------------------------------------------------
    # Early check.

    bp.C = 8
    addfails.@check(base + bp, [], (Top.Random, :early, (s, :noval, :uwhole, notboth)))

    #---------------------------------------------------------------------------------------
    # Late check.

    # Additional checks that topology matches potential links for regular blueprints.
    err = (s, true, (:m, ((:3, :c), (2, :b))), "Not a potential competition link.")
    addfails.@check(base + Top([
        0 0 0 0
        0 0 0 1
        0 1 0 0
        0 1 0 0
    ]), [], (Top.Matrix, :late, err))
    addfails.@check(base + Top([(:c, :d) => :b, :b => :d]), [], (Top.Adjacency, :late, err))

    # TODO: check *lazy* web calculation.

end

end
