module HalfSaturationTest

using EcologicalNetworksDynamics

using EcologicalNetworksDynamics.Tests: SL, @bpfails, addfails
using Test

const s, S = SL.EdgeField(:nutrients_producers, :half_saturation)

@testset "Nutrients.HalfSaturation" begin

    @test Nutrients.HalfSaturation isa Component
    @test fieldnames(Nutrients.HalfSaturation.Raw) == (:h,)
    @test fieldtypes(Nutrients.HalfSaturation.Flat) == (Float64,)
    @bpfails(Nutrients.HalfSaturation([-5]), Nutrients.HalfSaturation.Raw, :construct,
        (s, -5.0, (:u, (1,)), "Value cannot be negative."))

    base = Model(Foodweb([:a => [:b, :c]]), Nutrients.Nodes(3))
    m = base + Nutrients.HalfSaturation(5)
    @test m.nutrients.half_saturation == m.nutrients_producers.half_saturation == [
        5 5 5
        5 5 5
    ]

    addfails.@missing(Model(Foodweb([]), Nutrients.HalfSaturation([5])),
        Nutrients.Nodes, Nutrients.HalfSaturation, [Nutrients.HalfSaturation.Raw], nothing)
    addfails.@missing(Model(Nutrients.Nodes(3), Nutrients.HalfSaturation([5])),
        Foodweb, Nutrients.HalfSaturation, [Nutrients.HalfSaturation.Raw], nothing)

end

end
