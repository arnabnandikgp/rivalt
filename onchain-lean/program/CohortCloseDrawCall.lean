import CohortCloseDrawInput

namespace Program.CohortCloseDrawCall
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open CohortCloseRule (header)
open CohortCloseView (width)
open AccountView (dataPtr)
open FlatDefaultRule (token)
open CollectSequence (bind)
open FundSpec (Spec)
open FlatDefaultToken (Called Transfer Answer)
open FlatDefaultPackets (Sent forward)
open FlatDefaultSeedsTable (stage group Signer)
variable {q : CohortCloseWire.Slots} {b : CohortCloseRule.Bundle} {k : CohortClosePlan.Quote}
variable {s t u v : SvmState} {x : Ptr} {rt : StartRule.Runtime} {a : Bytes} {i z : Nat}
open CohortCloseDrawInput (Input Space amount)
open FlatDefaultSeedsTable (base initial)
open GovernInput (keyAfter)

def pay (b : CohortCloseRule.Bundle) (k : CohortClosePlan.Quote) : CashEntry.Call :=
  ⟨b.tok.raw.account.key,b.v.raw.account.key,b.mint.raw.account.key,b.w.raw.account.key,
    b.a.raw.account.key,none,amount k,6⟩

def send (q : CohortCloseWire.Slots) (k : CohortClosePlan.Quote) :=
  FlatDefault.pay q.m q.i q.mint q.a q.v q.w q.tok (amount k)

abbrev signed (s : SvmState) (b : CohortCloseRule.Bundle) :=
  fun u => Signer u (group s) b.cash

abbrev Packet (s u : SvmState) (x : Ptr) (q : CohortCloseWire.Slots)
    (b : CohortCloseRule.Bundle) (k : CohortClosePlan.Quote) :=
  Sent s u x (forward q.cash) (pay b k) (group s) (send q k) (stage s q.cash) (signed s b)

/-- The bank answers at the actual request with the insurance signer
and the selected amount. No success assumption is needed. -/
abbrev Service (s : SvmState) (q : CohortCloseWire.Slots) (b : CohortCloseRule.Bundle)
    (k : CohortClosePlan.Quote) :=
  ∀ u x, Packet s u x q b k → Answer s u q.cash b.cash x (group s) k.draw

theorem staged (s : SvmState) (q : CohortCloseWire.Slots) (k : CohortClosePlan.Quote) :
    send q k s = Cash.issue q.tok q.v q.mint q.w q.a (amount k) (group s) 1 (stage s q.cash) := by
  have alloc : stackAlloc 72 s = .ok (base s) {s with stackSp := base s} := rfl
  have copy : storeU64 (base s) 0 0x687475615f736e69 {s with stackSp := base s} =
      .ok () (initial s) := rfl
  have table : CPI.writePdaSignerSeeds3 (base s+8) (base s) 8
      (dataPtr q.m+42) 4 (dataPtr q.i+75) 1 (initial s) = .ok (group s) (stage s q.cash) :=
    FlatDefaultSeedsTable.written _ _ _ _ _
  rw [send,FlatDefault.pay,bind alloc,bind copy,bind table]

theorem issued (im : Input s q b) (hd : header rt b) (sp : Space q b)
    (room : 416 < s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (k : CohortClosePlan.Quote) : ∃ x u, Packet s u x q b k := by
  have fr := FlatDefaultSeedsTable.frame (s:=s) (by omega) q.cash
  have level := fr.level
  obtain ⟨ptr,u,step,packet,built⟩ := CashPacket.prepare
    (s:=stage s q.cash) (a:=forward q.cash) (amount k) (group s) 1 (by omega) (by omega) sp.windows
  have keys : CashCall.Addresses (stage s q.cash) (forward q.cash) (pay b k) :=
    ⟨keyAfter im.tok fr,keyAfter im.v.key fr,keyAfter im.mint fr,keyAfter im.w.key fr,keyAfter im.a fr,rfl⟩
  exact ⟨ptr,u,(staged s q k).trans step,built,packet,
    FlatDefaultSeedsTable.table (s:=s) (q:=q.cash) (b:=b.cash) (by omega) im.m im.i
      (width hd).m (width hd).i packet.record.above,CashCall.decoded packet keys rfl⟩

abbrev Moved (s t : SvmState) (q : CohortCloseWire.Slots) (b : CohortCloseRule.Bundle)
    (k : CohortClosePlan.Quote) :=
  Transfer s t q.cash b.cash k.draw ∧ Called s t 416 (pay b k) (signed s b)

theorem sent (im : Input s q b) (hd : header rt b) (sp : Space q b)
    (room : 416 < s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (service : Service s q b k) :
    Spec s (send q k) (token b.cash) (fun z => Moved s z q b k) := by
  obtain ⟨x,u,packet⟩ := issued im hd sp room hi k
  exact FlatDefaultToken.receipt (FlatDefaultSeedsTable.frame (s:=s) (by omega) q.cash)
    packet (service u x packet)

end Program.CohortCloseDrawCall
