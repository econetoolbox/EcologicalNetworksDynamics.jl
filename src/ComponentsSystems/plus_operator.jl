const BpLike = Union{Blueprint,BlueprintPack}

blueprints(bp::Blueprint) = (bp,)

"""
To allow constructs like `system += blueprint + blueprint`,
we need to provide a meaning to `blueprint + blueprint`.
(just an ordered collection of blueprints waiting to be eventually added to a system value)
"""
struct BlueprintSum
    bps::Vector{<:BpLike}
    BlueprintSum(p) = new(p)
    BlueprintSum() = new(Blueprint[])
end
blueprints(bs::BlueprintSum) = I.map(blueprints, bs.bps) |> I.flatten

Base.:+(a::BpLike, bp::BpLike) = BlueprintSum(BpLike[a, bp])
Base.:+(sum::BlueprintSum, bp::BpLike) = BlueprintSum(vcat(sum.bps, BpLike[bp]))
Base.:+(bp::BpLike, sum::BlueprintSum) = BlueprintSum(vcat(BpLike[bp], sum.bps))
Base.:+(a::BlueprintSum, b::BlueprintSum) = BlueprintSum(vcat(a.bps, b.bps))

# Fork by adding components with the + operator.
function Base.:+(s::System, bp::Union{BpLike,BlueprintSum})
    clone = copy(s)
    add!(clone, blueprints(bp)...)
    clone
end

function Base.show(io::IO, sum::BlueprintSum)
    print(io, "(")
    print(io, join(sum.bps, " + "))
    print(io, ")")
end

function Base.show(io::IO, ::MIME"text/plain", sum::BlueprintSum)
    print(io, "(")
    for bp in sum.bps
        print(io, "\n + ")
        if bp isa Blueprint
            display_short(io, bp; color = true)
        else
            packdisplay(io, bp)
        end
    end
    print(io, "\n)")
end
