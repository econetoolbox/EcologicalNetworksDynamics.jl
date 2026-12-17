"Test the packing of blueprints together into convenience aggregates."
module PackTest

using EcologicalNetworksDynamics.ComponentsSystems: CS, System, has_component

using EcologicalNetworksDynamics.Tests: @test_disp, @argfails
using Test

"Dummy blueprints to tests the feature."
module Blueprints
    using EcologicalNetworksDynamics.ComponentsSystems: CS, Blueprint, System
    # The plain value to wrap in a "system" in subsequent tests.
    struct Value
        d::Dict{Symbol,Any}
        Value() = new(Dict())
    end
    Base.copy(v::Value) = deepcopy(v)
    Base.getproperty(s::System{Value}, name::Symbol) = CS.value(s).d[name]

    struct A <: Blueprint{Value}
        a::Int64
    end
    CS.define_blueprint(A)

    struct B <: Blueprint{Value}
        b::Float64
    end
    CS.define_blueprint(B)

    struct C <: Blueprint{Value}
        u::String
        v::Symbol
    end
    CS.define_blueprint(C)

    struct D <: Blueprint{Value}
        e::String
        f::Symbol
    end
    CS.define_blueprint(D)

    struct X <: Blueprint{Value} end
    struct Y <: Blueprint{Value} end
    CS.define_blueprint(X)
    CS.define_blueprint(Y)

end

using .Blueprints: Value

define_component(name, V = Value; kwargs...) =
    CS.define_component(name, V, PackTest; kwargs...)

# Works with a component to expand into.
for C in [:A, :B, :C, :D, :X, :Y]
    define_component(C; blueprints = [:b => getfield(Blueprints, C)])
    eval(quote
        (::typeof($C))(args...; kwargs...) = $C.b(args...; kwargs...)
    end)
end
local A, B, C, D, X, Y # (reassure JuliaLS)

const Sub = CS.define_blueprint_pack(PackTest, :Sub; a = A, c = C)
const Pack = CS.define_blueprint_pack(PackTest, :Pack; b = B, sub = Sub, d = D)
CS.default(::Type{Sub}, ::Val{:c}) = ("u", :v)
CS.default(::Type{Pack}, ::Val{:b}) = 8

@testset "Packed blueprints." begin

    e = System{Value}()

    # Construct pack from blueprints.
    a, b, c, d = A.b(5), B.b(8), C.b("u", :v), D.b("e", :f)
    pk = Pack(b, Sub(a, c), d)

    # Iterate over all blueprints in the pack.
    @test collect(CS.blueprints(pk)) == [b, a, c, d]
    @test_disp(pk,
        """
        $Pack:
          .b: <B>:B(b: 8.0)
          .sub: $Sub:
            .a: <A>:A(a: 5)
            .c: <C>:C(u: "u", v: :v)
          .d: <D>:D(e: "e", f: :f)\
        """)

    # Alternate constructor.
    @test pk == Pack(; b = 8, sub = (; a = 5, c = ("u", :v)), d = ("e", :f))

    # Rely on default values.
    @test pk == Pack(; sub = (; a = 5), d = ("e", :f))

    # But check arguments still.
    @argfails(Pack(5), "Only keywords arguments are accepted for packed blueprints.")
    @argfails(Pack(; x = 7), "Unexpected input: :x.\nDid you mean: :b, :sub or :d?")
    @argfails(Pack(; sub = (; a = 5)), "No input provided for d and no default value.")

    # Bring them all at once.
    s = e + pk
    for cp in [A, B, C, D]
        @test has_component(s, cp)
    end

    # Seamlessly combine with sums and etc.
    hasall(s) =
        for cp in [A, B, C, D, X, Y]
            @test has_component(s, cp)
        end

    x, y = X.b(), Y.b()
    hasall(e + x + pk + y)
    hasall(e + pk + x + y)
    hasall(e + x + y + pk)

    # Edit fields by implicitly calling constructors.
    pk.d = ("E", :F)
    pk.sub.a = 7
    @test pk.d == D.b("E", :F)
    @test pk.sub.a == A.b(7)

    # Although direct blueprint input is also ok.
    pk.b = B.b(8)
    pk.sub.c = C.b("U", :V)
    @test pk.b == B.b(8)
    @test pk.sub.c == C.b("U", :V)

end

end
