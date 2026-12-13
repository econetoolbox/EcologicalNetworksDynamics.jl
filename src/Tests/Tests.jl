"""
Testing utils.
Not useful for end users, but heavily used in package automated testing
and useful to setup development environment with Revise for contributors.
"""
module Tests

"""
Edit quoted macrocall with the given location.
Useful when generating `@test` calls from within `@test_*` macro
but we want failures to point to the latter, not the former.
"""
function liftmcall(xp, src)
    xp.head == :macrocall || throw("Not a macrocall to be lifted: $xp.")
    xp.args[2] = src
    xp
end

include("./strings.jl")
include("./errors.jl")

# ==========================================================================================
# Exposed testing interface, with the collection of macros directly used in tests.
# Symbols are not imported here only to be directly used here,
# but also to be imported from within tests modules.

const T = Tests

using EcologicalNetworksDynamics:
    EN, ST, CS, I, SparseMatrix, SparseVector, errwith, withcontext, Option
using EcologicalNetworksDynamics.Display:
    rept, render_input, yellow, black, cyan, reset, italics
using EcologicalNetworksDynamics.Interface: IT, SL, VW, AD

using .Strings:
    showcompare,
    is_string, is_repr, is_disp,
    check_string, check_repr, check_disp, check_err,
    @test_string, @test_repr, @test_disp, @test_err
using .Errors:
    @fails, @fails_with, @genfailsmacro, FieldsCompare, WrongField, test_errsource, errfield

using Test

"""
Numerous exception types in the package have a `mess` field
to be tested as an error message.
"""
const mess = FieldsCompare.message

# Native julia exceptions.
@genfailsmacro errfails Base.ErrorException (; msg = mess)
@genfailsmacro argfails Base.ArgumentError (; msg = mess)
@genfailsmacro jl_deffails Base.UndefVarError (; world = nothing)
@genfailsmacro jl_callfails Base.MethodError (; world = nothing)
@genfailsmacro jl_basic_callfails Base.MethodError (;
    f = nothing,
    args = nothing,
    world = nothing,
)

# Network errors.
@genfailsmacro stofails EN.Storage.StorageError
@genfailsmacro labelfails EN.Storage.LabelError (; index = nothing)

# API utils errors.
@genfailsmacro aliasfails AD.AliasError (; mess)
@genfailsmacro u2dfails AD.Use2DErr (; mess)

#-------------------------------------------------------------------------------------------
# Framework errors.

@genfailsmacro propfails CS.PropertyError (; mess)
@genfailsmacro callfails CS.MethodCallError (; mess)
@genfailsmacro conflfails CS.ConflictError (; mess)

"Generate macros for failures in defining items."
macro genitemfailsfor(itemtype, name)
    itemtype = QuoteNode(itemtype)
    quote
        macro $name(xp, f...)
            src = $(esc(:__source__)) # (https://github.com/JuliaLang/julia/issues/62572)
            liftmcall(:($($T).@itemfails($xp, $($itemtype), $(f...))), src) |> esc
        end
    end
end
@genfailsmacro itemfails CS.ItemError (; mess)
@genitemfailsfor :blueprint bluefails
@genitemfailsfor :component compfails
@genitemfailsfor :method methfails

"Test various possible failures during `Framework.add!()`."
module addfails
    using ..T: T, I, CS, IT, @genfailsmacro, mess, rept, WrongField, italics, reset
    # (erroring here is always in the context of rethrowing from `catch`ing the checked err)
    reerrwith(args...; kwargs...) = T.errwith(args..., rethrow; kwargs...)
    "The `node` fields on `AddError` is easily tested as a *path* of blueprint types."
    function node(exp, node; skip_first = false)
        exp isa Vector ||
            reerrwith("not a path vector to compare against a node") do io
                println(io, rept(exp))
            end
        node isa CS.Node || reerrwith(WrongField, "not an `add!` node") do io
            println(io, rept(node))
        end
        act = CS.path(node)
        if skip_first
            popfirst!(act)
        end
        err() = reerrwith(WrongField, "wrong nodes path") do io
            if skip_first
                println(io, "  $italics(the first actual path step was skipped)$reset")
            end
            e = join(exp, ", ")
            a = join(act, ", ")
            T.showcompare(io, "[$e]", "[$a]") # (display vecs without leading type)
        end
        length(act) == length(exp) || err()
        for (e, a) in zip(exp, act)
            e === a || err()
        end
    end
    "It is okay to use a component singleton to compare against the type."
    comp(exp, act) =
        exp === act || reerrwith(WrongField, "wrong component") do io
            T.showcompare(io, exp, act)
        end
    comp(exp::CS.Component, act::CS.CompType) = comp(typeof(exp), act)
    @genfailsmacro bpconflict CS.ConflictWithBroughtComponent (; node, other_node = node)
    @genfailsmacro broughtalready CS.BroughtAlreadyInValue (; node)
    @genfailsmacro component CS.ComponentError (; mess)
    @genfailsmacro lower CS.LoweringAborted (; node)
    @genfailsmacro missing CS.MissingRequiredComponent (;
        node, Miss = comp, Comp = comp)
    @genfailsmacro sysconflict CS.ConflictWithSystemComponent (; node)
    # That one is more involved..
    @genfailsmacro check CS.HookCheckFailure (;
        # ..because it's forwarding underlying library exception..
        err = T.errfield(IT.BlueprintError),
        # ..so this should always be redundant with the above's :early vs :late 'step':
        late = nothing,
        # .. and the first element in the path should always be redundant with BP type:
        node = (e, a) -> node(e, a; skip_first = true),
    )
    # Keep a simple one around to check the framework itself.
    @genfailsmacro check_raw CS.HookCheckFailure (; node, err = (e, a) -> mess(e, a.mess))
end

#-------------------------------------------------------------------------------------------
# Special-case uncomfortable comparisons.


"Test report 'value', which may possibly be the special `NoValue` marker, aliased :noval."
compare_values(exp, act) = FieldsCompare.default(exp, act)
function compare_values(exp::Symbol, act::Type{<:IT.NoValue})
    exp == :noval && return
    @invoke compare_values(exp::Any, act::Any)
end

"""
Test report ref values,
using `:u` and `:m` to refer to either `UserRef` or `ModelRef`,
and `:whole` to expect `$(IT.wholedata)`.
"""
function compare_refs((type, ref)::Tuple{Symbol,Any}, act)
    T = if type == :u
        IT.UserRef
    elseif type == :m
        IT.ModelRef
    else
        errwith("Invalid expected input reference qualifier:", rethrow) do io
            showcompare(io, "$cyan:u$reset (`UserRef`) or $cyan:r$reset (`ModelRef`)", type)
        end
    end
    act isa T || errwith("Wrong type of input reference") do io
        showcompare(io, T, act)
    end
    if ref == :whole
        ref = IT.wholedata
    end
    FieldsCompare.value(ref, act.ref)
end
"For convenience, use directly use `:uwhole` or `:mwhole`."
compare_refs(exp::Symbol, act) =
    if exp == :uwhole
        compare_refs((:u, :whole), act)
    elseif exp == :mwhole
        compare_refs((:m, :whole), act)
    else
        @invoke compare_refs(exp::Any, act)
    end
compare_refs(exp, _) =
    errwith("Invalid expected input reference qualifier:", rethrow) do io
        showcompare(io, "`(:u, ref)` or `(:m, ref)` or `:uwhole` or `:mwhole`", exp)
    end

"Test selector value, using tuples of symbols for their content."
test_selector(exp, ::SL.Selector) =
    errwith("Not a tuple of symbols to compare against data kind:", rethrow) do io
        showcompare(io, "data kind spec like (:class, :field)", exp)
    end
test_selector(exp::Tuple{Vararg{Symbol}}, act::SL.Selector) =
    FieldsCompare.value(exp, SL.content(act))

const value, ref = compare_values, compare_refs

FieldsCompare.default(exp::NamedTuple, act::IT.Allometry) =
    FieldsCompare.default(IT.Allometry(; exp...), act)

#-------------------------------------------------------------------------------------------
# Exposed library errors.

@genfailsmacro convfails IT.ConvertError (; value, ref, mess)
@genfailsmacro listfails IT.ListError (;
    mess, tag = nothing, path = FieldsCompare.value)
@genfailsmacro checkfails IT.CheckError (; value, ref, mess)

const src = T.errfield(IT.CheckError)
@genfailsmacro bpfails IT.BlueprintError (; src)
@genfailsmacro mutfails IT.MutationError (; src)

@genfailsmacro viewfails IT.Views.Error (; src, query = nothing)
#                                               ^^^^^ (redundant with test lhs)
@genfailsmacro immutfails IT.Views.ImmutableError

# Systematic redirection of `src` field testing for these type.
# (useful to have addfails.@check invocations correctly forward flow)
T.test_errsource(err, E::Type{IT.CheckError}, fields, checks = (;)) =
    @invoke T.test_errsource(err, E::Type, fields, (; value, ref, mess, checks...))
T.test_errsource(err, E::Type{IT.BlueprintError}, fields, checks = (;)) =
    @invoke T.test_errsource(err, E::Type, fields,
        (; src = T.errfield(IT.CheckError), checks...))

#-------------------------------------------------------------------------------------------
# (reassure JuliaLS)

macro aliasfails end
macro argfails end
macro bluefails end
macro bpfails end
macro callfails end
macro checkfails end
macro compfails end
macro conflfails end
macro convfails end
macro errfails end
macro immutfails end
macro jl_basic_callfails end
macro jl_callfails end
macro jl_deffails end
macro labelfails end
macro listfails end
macro methfails end
macro mutfails end
macro propfails end
macro stofails end
macro u2dfails end
macro viewfails end

end
