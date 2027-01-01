import CohortCloseFunds
import CohortCloseView
import CohortCloseSettlement
import CohortCloseFinishStep
import FlatDefaultTests

namespace Program.CohortCloseDrawInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open AccountView (dataPtr keyPtr)
open FlatDefaultRule (cap)
open FundBuffer (Source)
open CohortCloseFinishStep (Apart)
open JournalOpenSpace (Parent)
open FlatDefaultPackets (forward)
variable {q : CohortCloseWire.Slots} {b : CohortCloseRule.Bundle} {k : CohortClosePlan.Quote}
variable {s v : SvmState} {p : Ptr} {a d : Bytes} {i z : Nat}
open LeanSVM.Verify.CpiInvokeAuto

/-- Only the rows still read when the conditional insurance payment
starts. In particular the staged isolated position is not an input. -/
structure Input (s : SvmState) (q : CohortCloseWire.Slots) (b : CohortCloseRule.Bundle) : Prop where
  m : Source s (dataPtr q.m) b.m.raw.data
  i : Source s (dataPtr q.i) b.i.raw.data
  j : Source s (dataPtr q.j) b.j.raw.data
  risk : Source s (dataPtr q.risk) b.risk.raw.data
  pool : Source s (dataPtr q.pool) b.pool.raw.data
  v : Parent s q.v b.v
  w : Parent s q.w b.w
  mint : Address.Stored s (keyPtr q.mint) b.mint.raw.account.key
  a : Address.Stored s (keyPtr q.a) b.a.raw.account.key
  tok : Address.Stored s (keyPtr q.tok) b.tok.raw.account.key

theorem input {msg : Bytes} (im : CohortCloseView.View s q msg b) : Input s q b :=
  let d := im.data
  ⟨⟨d.m.bytes,d.m.above⟩,⟨d.i.bytes,d.i.above⟩,⟨d.j.bytes,d.j.above⟩,
    ⟨d.risk.bytes,d.risk.above⟩,⟨d.pool.bytes,d.pool.above⟩,d.v,d.w,d.mint.key,d.a.key,d.tok.key⟩

def Span (q : CohortCloseWire.Slots) (b : CohortCloseRule.Bundle) (p : Ptr) (z : Nat) :=
  Apart p z (dataPtr q.v) b.v.raw.data.length ∧ Apart p z (dataPtr q.w) b.w.raw.data.length

structure Space (q : CohortCloseWire.Slots) (b : CohortCloseRule.Bundle) : Prop where
  windows : ∀ a ∈ CashPacket.views (forward q.cash), AccWindow a
  j : Span q b (dataPtr q.j) b.j.raw.data.length
  i : Span q b (dataPtr q.i) b.i.raw.data.length
  risk : Span q b (dataPtr q.risk) b.risk.raw.data.length
  sep : Apart (dataPtr q.j) b.j.raw.data.length (dataPtr q.i) b.i.raw.data.length

def amount (k : CohortClosePlan.Quote) := UInt64.ofNat k.draw

theorem fits (bound : k.draw ≤ cap) : (amount k).toNat = k.draw := by
  rw [amount,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (Nat.lt_of_le_of_lt bound (by decide : cap < 2^64))]

end Program.CohortCloseDrawInput
