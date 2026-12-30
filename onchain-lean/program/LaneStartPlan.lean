import LaneStartRent

namespace Program.LaneStartPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open ProducerStage (Asked Tried)
open CreateBank (Allocated cost funds)
open LaneStartWire (positionSeeds laneSeeds)
open FirmEnrollOpen (runtime)
variable {s t u v : SvmState} {o m r y pid ma rg market : Ptr}
    {owner pos lane sys : Raw} {env : Governance.Env} {addr : List Bytes → Option Key}
    {mf rf : UInt64} {mb rb : UInt8} {root listed ident : Raw}

open LaneStartHost (first both calls)
open LaneStartWire (headers selector)
open LaneStartRent (Request)
variable {gov cfg budget prod code book price : Raw} {g c a f i j p z b l n : Nat}
    {extra : List Raw} {other : List Nat} {ix : Bytes}


def Front (e : FirmRule.Env) (gov owner cfg r m k b sys : Raw) (ix : Bytes) :=
  ix.take 8 = selector ∧ headers e gov owner cfg r m k b sys = true

abbrev rows (gov owner cfg r m k b pos lane prod code book price sys : Raw) (extra : List Raw) :=
  gov::owner::cfg::r::m::k::b::pos::lane::prod::code::book::price::sys::extra

abbrev money (g cash c a f i j : Nat) (mf rf : UInt64) (p z b l n : Nat) (other : List Nat) :=
  g::cash::c::a::f::i::j::mf.toNat::rf.toNat::p::z::b::l::n::other

variable (distinct : LaneStartHost.early (rows gov owner cfg ident root listed budget pos lane prod code book price sys extra) = true)
include distinct

theorem one :
    first (runtime s env addr) ix (rows gov owner cfg ident root listed budget pos lane prod code book price sys extra)
      (money g (funds s o) c a f i j mf rf p z b l n other) = some mb ↔
    Front (runtime s env addr).env gov owner cfg ident root listed budget sys ix ∧
      Asked env owner pos sys mf (positionSeeds root listed) mb := by
  by_cases zero : mf = 0
  · subst mf
    unfold rows at distinct
    simp [first,rows,money,distinct,Front,headers,Asked,guard,Option.bind_eq_some_iff,
      MakerInitRule.fresh,CreateFresh.Ready,Creation.payer,runtime,and_assoc]
    grind
  · have ne : mf.toNat ≠ 0 := fun eq => zero (UInt64.toNat_inj.mp eq)
    unfold money
    cases eq : mf.toNat with
    | zero => contradiction
    | succ => simp [first,Asked,CreateFresh.Ready,zero]

theorem two :
    both (runtime s env addr) ix (rows gov owner cfg ident root listed budget pos lane prod code book price sys extra)
      (money g (funds s o) c a f i j mf rf p z b l n other) = some (mb,rb) ↔
    Front (runtime s env addr).env gov owner cfg ident root listed budget sys ix ∧
      Request s o env owner pos lane sys mf rf root listed ident mb rb := by
  unfold both
  simp only [Bind.bind,Option.bind_eq_some_iff,one distinct]
  by_cases zero : rf = 0
  · subst rf
    have priceEq : cost s 157 = ProducerRegistration.rent (runtime s env addr) 157 :=
      ProducerRent.price s env addr 157
    simp [Request,priceEq,money,guard,Option.bind_eq_some_iff,MakerInitRule.fresh,
      Asked,CreateFresh.Ready,Creation.payer,runtime,and_assoc,Front,headers]
    grind
  · have ne : rf.toNat ≠ 0 := fun eq => zero (UInt64.toNat_inj.mp eq)
    unfold money
    cases eq : rf.toNat with
    | zero => contradiction
    | succ => simp [Request,Asked,CreateFresh.Ready,zero]

end Program.LaneStartPlan
