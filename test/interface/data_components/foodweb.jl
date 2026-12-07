module FoodwebTest

using EcologicalNetworksDynamics
using SparseArrays
using Random

using EcologicalNetworksDynamics.Tests: EN, ST, CS, IT, VW, SL, @immutfails, @test_disp
using Test

@testset "Foodweb." begin

    A = Bool[
        0 0 0 0
        1 0 0 0
        0 0 0 0
        1 1 1 0
    ]
    bp = Foodweb.Matrix(A)
    m = Model(Species("abcd"), bp)

    # Expanding the foodweb produces extra subclasses.
    @test_disp(m,
        """
        Model (alias for $(CS.System){$(ST.Network)}) with 3 components:
          - Species: 4 (:a, :b, :c, :d)
          - TrophicType: [:producer, :consumer, :producer, :consumer]
          - Foodweb: 4 links, 2 bottoms, 2 predating, 3 preyed, 1 top.\
        """)

    # Aliases.
    @test m.trophic === m.foodweb
    @test m.trophic.matrix === m.trophic.A
    @test m.trophic.matrix === m.foodweb.A
    @test m.trophic.matrix === m.A

    # Subclasses/webs brought by the web.
    @test m.tops.mask == [0, 0, 0, 1]
    @test m.preys.mask == [1, 1, 1, 0]
    @test m.herbivory.matrix == [
        0 0 0 0
        1 0 0 0
        0 0 0 0
        1 0 1 0
    ]
    @test m.carnivory.matrix == [
        0 0 0 0
        0 0 0 0
        0 0 0 0
        0 1 0 0
    ]

    # Aliases.
    @test m.trophic.herbivory == m.herbivory
    @test m.trophic.carnivory == m.carnivory

    # Calculated trophic levels.
    View = VW.NodeFieldView{SL.NodeField(:species,:trophic_level)[1],Float64}
    @test m.trophic.level ≈ [1, 2, 1, 2 + 1 / 3]
    @immutfails(m.trophic.level[:d] = 1, View)

    # Construct from random models.
    # (further interface checking tested elsewhere as part of typical kwargs helpers use)
    Random.seed!(12)
    fw = Foodweb(:niche; S = 5, L = 5)
    @test fw.A == sparse([
        0 0 0 1 1
        1 1 0 0 0
        0 0 0 0 1
        0 0 0 0 0
        0 0 0 0 0
    ])
    fw = Foodweb(:cascade; S = 5, C = 0.2)
    @test fw.A == sparse([
        0 0 0 0 1
        0 0 0 1 1
        0 0 0 1 0
        0 0 0 0 1
        0 0 0 0 0
    ])

end

end
