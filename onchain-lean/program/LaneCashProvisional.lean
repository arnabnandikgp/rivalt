import LaneCashPacked
import LaneEndBudgetFields

namespace Program.LaneCashProvisional
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap n : Nat} {a : Accounts} {plan : Plan}

open LaneCashClaimBody (rates values amounts)
open LaneCashWire (money market)
open LaneCashPlan (out)
open LaneCashEvents (revision first changed)
open LaneEndWire (set)
open LaneEndField (same len)
open Portfolio (Row valid due settled)
open WideDivide (pack)
open WideMemory (value)
variable {x : Row} {y : LaneCashMove.Funds} {ks : List Key} {pair : Option LaneCashPlan.AccountsPaid}

/-- Account projections after payment but before the position copy or either revision bump. -/
def root (a : Accounts) (plan : Plan) := set a.margin 83 8 plan.after.free
def slot (a : Accounts) (plan : Plan) :=
  set (set a.position 45 8 plan.after.cash) 149 8 plan.after.fraction

structure Shape (a : Accounts) : Prop where
  margin : a.margin.data.length = 1698
  owner : CashWire.key a.margin 42 = a.owner.account.key
  domain : CashWire.key a.margin 10 = a.domain.account.key
  position : a.position.data.length = 157
  market : field a.position 53 4 = LaneCashWire.market a
  execution : a.execution.data.length = 124
  link : CashWire.key a.execution 42 = a.domain.account.key

theorem shape {e : FirmRule.Env} {msg : Bytes} (h : LaneCashWire.bound e a msg = true) :
    Shape a := by
  simp only [LaneCashWire.bound,LaneCashWire.root,LaneCashWire.isolated,LaneCashWire.directory,
    FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq] at h
  constructor <;> first | exact h.2 | grind

theorem ms (h : Shape a) : (root a plan).data.length = 1698 := by
  have sz := h.margin
  rw [root,len (by omega),sz]

theorem ps (h : Shape a) : (slot a plan).data.length = 157 := by
  have sz := h.position
  have fit : 45+8 ≤ a.position.data.length := by omega
  rw [slot,len (by rw [len fit];omega),len fit,sz]

theorem fixed (h : Shape a) (plan : Plan) (i j : Nat) (low : 53 ≤ i) (hi : i+j ≤ 149) :
    read (slot a plan).data i j = read a.position.data i j := by
  have sz := h.position
  have fit : 45+8 ≤ a.position.data.length := by omega
  rw [slot,same (by rw [len fit];omega) (.inl hi),same fit (.inr low)]

theorem fieldAt (h : Shape a) (plan : Plan) (i j : Nat) (low : 53 ≤ i) (hi : i+j ≤ 149) :
    field (slot a plan) i j = field a.position i j :=
  LaneEndBudgetFields.sliceEq (by rw [ps h];omega) (by rw [h.position];omega)
    (fixed h plan i j low hi)

theorem signed (h : Shape a) (plan : Plan) (i : Nat) (lo : 81 ≤ i) (hi : i ≤ 113) :
    RiskWire.signed (slot a plan).data i 16 = RiskWire.signed a.position.data i 16 := by
  rw [RiskWire.signed,RiskWire.signed,fixed h plan i 16 (by omega) (by omega)]

theorem cash (h : Shape a) (fit : plan.after.cash < 2^64) :
    field (slot a plan) 45 8 = encode 8 plan.after.cash := by
  have sz := h.position
  have room : 45+8 ≤ a.position.data.length := by omega
  rw [field,LaneEndEventWord.slice _ _ _ (by rw [ps h];omega),slot,
    same (by rw [len room];omega) (.inl (by decide)),LaneEndField.store room fit]

theorem copied (h : Shape a) (plan : Plan) :
    put (slot a plan).data 81 (values plan) = (LaneCashOutcome.position a plan).data := by
  have sz := h.position
  have room : 45+8 ≤ a.position.data.length := by omega
  exact (OwnerDual.reversePut (set a.position 45 8 plan.after.cash).data
    (values plan) (encode 8 plan.after.fraction) 81 149 (by simp [values,Cross.enc,width])
    (by rw [width,len room];omega)).symm

end Program.LaneCashProvisional
