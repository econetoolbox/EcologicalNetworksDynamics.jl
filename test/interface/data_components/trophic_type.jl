module TrophicTypeTest

using EcologicalNetworksDynamics

using EcologicalNetworksDynamics.Tests: SL, VW, @bpfails, @immutfails
using Test

const s, S = SL.NodeField(:species, :trophic_type)
const View = VW.NodeFieldView{s,Symbol}

@testset "TrophicType." begin

    @test TrophicType isa Component
    @test fieldnames(TrophicType.Raw) == (:tt,)
    @test fieldtypes(TrophicType.Flat) == (Symbol,)
    @bpfails(TrophicType(:x),
        TrophicType.Flat, :construct,
        (s, :x, :uwhole, "Expected one of :producer or :consumer."))

    m = Model(TrophicType([:producer, :producer, :consumer]))
    @test m.species.trophic_type == [:producer, :producer, :consumer]

    # Expanding the field produces extra subclasses.
    @test m.producers.mask == [1, 1, 0]
    @test m.consumers.mask == [0, 0, 1]

    # And an extra web.
    @test m.inter_producer.matrix == [ # Useless but consistent and not actually stored.
        1 1
        1 1
    ]
    @test m.producers.matrix == m.inter_producer.matrix # Alias.

    # Topology is further defined on this field, so it is readonly.
    @immutfails(m.species.trophic_type[1] = :consumer, View)

end

end
