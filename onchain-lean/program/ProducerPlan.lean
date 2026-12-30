import ProducerRent

namespace Program.ProducerPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open ProducerSeeds
open ProducerStage (Asked Tried)
open CreateBank (Allocated cost funds)
open ProducerRegistration (marginSeeds registrationSeeds)
open FirmEnrollOpen (runtime)
variable {s t u v : SvmState} {o m r y pid msg : Ptr}
    {owner cap reg sys : Raw} {env : Governance.Env} {addr : List Bytes → Option Key}
    {mf rf : UInt64} {mb rb : UInt8} {ix : Bytes}
open ProducerRegistration (firstCall bothCalls attempts allocated marginData registrationData funded domain selector)
open ProducerRent (Request)
variable {gov cfg dom prod code : Raw} {g c a p z j : Nat} {extra : List Raw} {other : List Nat}

def Front (e : FirmRule.Env) (gov owner cfg dom : Raw) (ix : Bytes) :=
  ix.take 8 = selector ∧ 12 ≤ ix.length ∧ gov.signer = true ∧ owner.signer = true ∧
    owner.account.writable = true ∧ FirmWriteRule.record e cfg 42 FirmWriteRule.cfgTag = true ∧
    FirmWriteRule.record e dom 82 LaneEndWire.domainTag = true

abbrev rows (gov owner cfg dom cap reg prod code sys : Raw) (extra : List Raw) :=
  gov::owner::cfg::dom::cap::reg::prod::code::sys::extra

abbrev money (g cash c a : Nat) (mf rf : UInt64) (p z j : Nat) (other : List Nat) :=
  g::cash::c::a::mf.toNat::rf.toNat::p::z::j::other

theorem one :
    firstCall (runtime s env addr) ix (rows gov owner cfg dom cap reg prod code sys extra)
      (money g (funds s o) c a mf rf p z j other) = some mb ↔
    Front (runtime s env addr).env gov owner cfg dom ix ∧
      Asked env owner cap sys mf (marginSeeds owner ix) mb := by
  by_cases zero : mf = 0
  · subst mf
    simp [firstCall,money,Front,Asked,guard,Option.bind_eq_some_iff,MakerInitRule.fresh,
      CreateFresh.Ready,Creation.payer,runtime,and_assoc]
    grind
  · have ne : mf.toNat ≠ 0 := fun eq => zero (UInt64.toNat_inj.mp eq)
    unfold money
    cases eq : mf.toNat with
    | zero => contradiction
    | succ => simp [firstCall,Asked,CreateFresh.Ready,zero]

theorem two :
    bothCalls (runtime s env addr) ix (rows gov owner cfg dom cap reg prod code sys extra)
      (money g (funds s o) c a mf rf p z j other) = some (mb,rb) ↔
    Front (runtime s env addr).env gov owner cfg dom ix ∧
      Request s o env owner cap reg sys mf rf ix mb rb := by
  unfold bothCalls
  simp only [Bind.bind,Option.bind_eq_some_iff,one]
  by_cases zero : rf = 0
  · subst rf
    have price : cost s 1698 = ProducerRegistration.rent (runtime s env addr) 1698 :=
      ProducerRent.price s env addr 1698
    simp [Request,price,money,guard,Option.bind_eq_some_iff,MakerInitRule.fresh,
      Asked,CreateFresh.Ready,Creation.payer,runtime,and_assoc,Front]
    grind
  · have ne : rf.toNat ≠ 0 := fun eq => zero (UInt64.toNat_inj.mp eq)
    unfold money
    cases eq : rf.toNat with
    | zero => contradiction
    | succ => simp [Request,Asked,CreateFresh.Ready,zero]

end Program.ProducerPlan
