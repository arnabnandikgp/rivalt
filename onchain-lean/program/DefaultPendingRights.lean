import DefaultPendingBinding

namespace Program.DefaultPendingRights
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultPendingFields (Data Width)
open DefaultPendingPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open DefaultPendingBank (Bank)
open DefaultPendingStored (Written)
open DefaultPendingRent (accepted commit)
open AdlPermitExposure (equity)
open BankWire (message)
open CreateBank (funds)
variable {all : List Row}

/-- The pending flag changes future admission. It moves no collateral,
trading or funding claims, positions, cohort contributions or existing holds. -/
def protectedRows (b : Bundle) (rest : List Row) :=
  b.d::b.m::b.st::b.ma::b.ip::b.l::b.r::b.sys::rest

structure Issued (rt : Runtime) (slot : UInt64) (msg : Bytes)
    (b : Bundle) (rest : List Row) (k : UInt8) (after : Bundle) : Prop where
  payer : b.g.raw.signer = true ∧ b.g.raw.account.writable = true
  origin : linked b.ip b.ma 10 ∧ linked b.ma b.d 10 ∧ linked b.risk b.m 43
  fresh : byte b.risk.raw 242 = 0
  authorization : rt.find (seeds b msg) = some (after.dst.raw.account.key,k)
  observation : TradeDecision.Valid b.st.raw b.risk.raw slot.toNat rt.now
  currentDeficit : 0 < (-equity b.ip.raw b.risk.raw).toNat ∧ (-equity b.ip.raw b.risk.raw).toNat < 2^127
  fields : DefaultPendingBinding.Bound after.dst.raw slot b k
  pending : DefaultPendingBinding.Pending after.risk.raw b.risk.raw
  checked : preview msg b.risk.raw
  width : after.dst.raw.data.length = 198
  unchanged : protectedRows after rest = protectedRows b rest
  riskFrame : after.risk.raw.account = b.risk.raw.account ∧ after.risk.funds = b.risk.funds
  identity : after.g.raw = b.g.raw ∧ after.dst.raw.account.key = b.dst.raw.account.key
  conserved : after.g.funds.toNat + after.dst.funds.toNat = b.g.funds.toNat + b.dst.funds.toNat
  reserve : after.dst.funds.toNat = max b.dst.funds.toNat (326 * rt.rate)
  program : after.dst.raw.account.program = rt.env.program

theorem issued (h : admitCase rt s.slot msg b rest k) (post : Written s t q rt msg b k) :
    Issued rt s.slot msg b rest k (output rt s.slot b k) := by
  have cap := (DefaultPendingRent.amount post).2.2
  obtain ⟨money,charge,_,owner,dst⟩ :=
    DefaultPendingPlan.funded (msg:=msg) (slot:=s.slot) (k:=k) h.2.2.2.1 cap
  obtain ⟨⟨_,risk,src,_⟩,clear,_,⟨live,leg,cash,_,_,neg⟩,checked⟩ := h.2.2.2.2
  have valid : TradeDecision.Valid b.st.raw b.risk.raw s.slot.toNat rt.now := by
    simp only [TradeDecision.outcome,Option.or_eq_none_iff,TradeDecision.price,
      TradePolicy.profile,TradePolicy.current,TradeDecision.Valid,TradeDecision.pass,
      and_true,and_assoc,RouteRule.Recent] at live ⊢
    exact live
  have limit := (AdlPermitNet.range leg valid.2.2.2.2.2.2.2.2.2 cash).1
  exact ⟨⟨h.2.2.1.1.1,h.2.2.1.1.2.1⟩,⟨src.2.2.1,src.1.2.1,risk.2.2.1⟩,clear,
    h.2.2.2.1.1,valid,⟨by omega,by omega⟩,DefaultPendingBinding.bound h,
    DefaultPendingBinding.pending _ (DefaultPendingFields.width h.2.2.1).risk,checked,
    (DefaultPendingPlan.size h).1,rfl,⟨rfl,rfl⟩,⟨rfl,dst⟩,money,charge,owner⟩

theorem revisions {after : Bundle} (issue : Issued rt slot msg b rest k after) :
    (byte b.risk.raw 213 = 0 ∧
      advance b.risk.raw 222 = (word b.risk.raw 222).toNat + 1 ∧
      advance b.risk.raw 214 = (word b.risk.raw 214).toNat + 1) ∨
    (byte b.risk.raw 213 = 1 ∧
      advance b.risk.raw 222 = (word b.risk.raw 222).toNat ∧
      advance b.risk.raw 214 = (word b.risk.raw 214).toNat) := by
  have cap := issue.checked.2.2.1
  by_cases normal : byte b.risk.raw 213 = 0
  · exact .inl ⟨normal,by simp [advance,normal],by simp [advance,normal]⟩
  · have one : byte b.risk.raw 213 = 1 := by
      rw [UInt8.le_iff_toNat_le,UInt8.toNat_one] at cap
      rw [← UInt8.toNat_inj,UInt8.toNat_zero] at normal
      rw [← UInt8.toNat_inj,UInt8.toNat_one]
      omega
    exact .inr ⟨one,by simp [advance,normal],by simp [advance,normal]⟩

/-- A new PDA and a different payer still cannot create a second
isolated incident on this unchanged risk entry. -/
theorem once {after next : Bundle} (issue : Issued rt slot msg b rest k after)
    (same : next.risk = after.risk) (rt' : Runtime) (slot' : UInt64) (msg' : Bytes) (tail : List Row) :
    attempt rt' slot' msg' (rows next tail) = none := by
  cases eq : attempt rt' slot' msg' (rows next tail) with
  | none => rfl
  | some out =>
    obtain ⟨out,ev⟩ := out
    obtain ⟨_,req,_⟩ := DefaultPendingPlan.attempted.mp eq
    have fresh := req.2.2.2.2.2.1
    rw [same,issue.pending.isolated] at fresh
    contradiction

theorem receipt (h : Bank s p len xs rt all) (ok : accepted s p xs = some t) :
    ∃ b rest k, all = rows b rest ∧
      commit rt s.slot (message s p xs len) all =
        some (rows (output rt s.slot b k) rest,event b) ∧
      admitCase rt s.slot (message s p xs len) b rest k ∧
      Written s t (slots p xs len) rt (message s p xs len) b k ∧
      Issued rt s.slot (message s p xs len) b rest k (output rt s.slot b k) ∧
      (output rt s.slot b k).g.funds.toNat = funds t (accPtr p xs 0) ∧
      (output rt s.slot b k).dst.funds.toNat = funds t (accPtr p xs 9) := by
  obtain ⟨b,rest,k,eq,good,write,report⟩ := DefaultPendingRent.receipt h ok
  obtain ⟨payer,destination,_⟩ := DefaultPendingRent.amount write
  exact ⟨b,rest,k,eq,report,good,write,issued good write,payer,destination⟩

end Program.DefaultPendingRights
