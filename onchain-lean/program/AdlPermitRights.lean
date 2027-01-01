import AdlPermitBinding

namespace Program.AdlPermitRights
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitFields (Data Width)
open AdlPermitPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open AdlPermitBank (Bank)
open AdlPermitStored (Written)
open AdlPermitRent (accepted commit)
open AdlPermitExposure (equity)
open BankWire (message)
open CreateBank (funds)
variable {all : List Row}

/-- Authority creation touches neither the financial rows nor their page.
A later pair operation has to check its own counterparties and limits. -/
def protectedRows (b : Bundle) (rest : List Row) :=
  b.d::b.m::b.st::b.role::b.risk::b.e::b.ma::b.ip::b.l::b.r::b.sys::rest

structure Issued (rt : Runtime) (slot : UInt64) (msg : Bytes)
    (b : Bundle) (rest : List Row) (k : UInt8) (after : Bundle) : Prop where
  guardian : b.g.raw.signer = true ∧ guardian rt b
  origin : linked b.e b.ip 62 ∧ linked b.ip b.ma 10
  version : word b.ip.raw 129 = word b.e.raw 94 ∧
    word b.e.raw 46 = word b.risk.raw 222 ∧ word b.e.raw 54 = word b.risk.raw 214
  authorization : scope rt msg b ∧ rt.find (seeds b msg) = some (after.dst.raw.account.key,k)
  observation : TradeDecision.Valid b.st.raw b.risk.raw slot.toNat rt.now
  currentDeficit : 0 < (-equity b.ip.raw b.risk.raw).toNat ∧ (-equity b.ip.raw b.risk.raw).toNat < 2^127
  fields : AdlPermitBinding.Bound after.dst.raw msg b k
  width : after.dst.raw.data.length = 208
  unchanged : protectedRows after rest = protectedRows b rest
  identity : after.g.raw = b.g.raw ∧ after.dst.raw.account.key = b.dst.raw.account.key
  conserved : after.g.funds.toNat + after.dst.funds.toNat = b.g.funds.toNat + b.dst.funds.toNat
  reserve : after.dst.funds.toNat = max b.dst.funds.toNat (336 * rt.rate)
  program : after.dst.raw.account.program = rt.env.program

theorem issued (h : admitCase rt slot msg b rest k) (post : Written s t q rt msg b k) :
    Issued rt slot msg b rest k (output rt msg b k) := by
  have cap := (AdlPermitRent.amount post).2.2
  obtain ⟨money,charge,_,owner,dst⟩ := AdlPermitPlan.funded (msg:=msg) (k:=k) h.2.2.2.1 cap
  obtain ⟨⟨_,role,det,src,_⟩,_,sc,_,live,leg,cash,_,_,neg⟩ := h.2.2.2.2
  have valid : TradeDecision.Valid b.st.raw b.risk.raw slot.toNat rt.now := by
    simp only [TradeDecision.outcome,Option.or_eq_none_iff,TradeDecision.price,
      TradePolicy.profile,TradePolicy.current,TradeDecision.Valid,TradeDecision.pass,
      and_true,and_assoc,RouteRule.Recent] at live ⊢
    exact live
  have limit := (AdlPermitNet.range leg valid.2.2.2.2.2.2.2.2.2 cash).1
  exact ⟨⟨h.2.2.1.1.1,role⟩,⟨src.2.2,src.2.1.2.1⟩,
    ⟨sc.2.2.2.2.2.2.1,det.2.2.2.2.2.1,det.2.2.2.2.2.2⟩,⟨sc,h.2.2.2.1.1⟩,
    valid,⟨by omega,by omega⟩,AdlPermitBinding.bound h,(AdlPermitPlan.size h).1,rfl,
    ⟨rfl,dst⟩,money,charge,owner⟩

/-- A destination holding an issued permit cannot be initialized again.
This statement makes no claim about later closing or consuming a permit. -/
theorem once {after next : Bundle} (issue : Issued rt slot msg b rest k after)
    (same : next.dst = after.dst) (rt' : Runtime) (slot' : UInt64) (msg' : Bytes) (tail : List Row) :
    attempt rt' slot' msg' (rows next tail) = none := by
  cases eq : attempt rt' slot' msg' (rows next tail) with
  | none => rfl
  | some out =>
    obtain ⟨out,ev⟩ := out
    obtain ⟨_,req,_⟩ := AdlPermitPlan.attempted.mp eq
    have empty : next.dst.raw.data = [] := req.2.2.2.1.2.1.2.2.1
    have size := issue.width
    rw [same] at empty
    rw [empty] at size
    contradiction

theorem receipt (h : Bank s p len xs rt all) (ok : accepted s p xs = some t) :
    ∃ b rest k, all = rows b rest ∧
      commit rt s.slot (message s p xs len) all =
        some (rows (output rt (message s p xs len) b k) rest,event (message s p xs len) b) ∧
      admitCase rt s.slot (message s p xs len) b rest k ∧
      Written s t (slots p xs len) rt (message s p xs len) b k ∧
      Issued rt s.slot (message s p xs len) b rest k (output rt (message s p xs len) b k) ∧
      (output rt (message s p xs len) b k).g.funds.toNat = funds t (accPtr p xs 0) ∧
      (output rt (message s p xs len) b k).dst.funds.toNat = funds t (accPtr p xs 11) := by
  obtain ⟨b,rest,k,eq,good,write,report⟩ := AdlPermitRent.receipt h ok
  obtain ⟨payer,destination,_⟩ := AdlPermitRent.amount write
  exact ⟨b,rest,k,eq,report,good,write,issued good write,payer,destination⟩

end Program.AdlPermitRights
