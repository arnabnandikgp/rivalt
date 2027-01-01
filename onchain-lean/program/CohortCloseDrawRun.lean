import CohortCloseDrawEffect

namespace Program.CohortCloseDrawRun
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open CohortCloseRule (header)
open CohortCloseView (width)
open CohortCloseSettlement (budget gross)
open AccountView (dataPtr)
open FlatDefaultRule (source custody cap)
open LaneEndSigns (wordNat)
open SweepFeesMath (plus minus)
open SweepFeesEligible (load)
variable {q : CohortCloseWire.Slots} {b : CohortCloseRule.Bundle} {k : CohortClosePlan.Quote}
variable {s t u v : SvmState} {n g : Ptr} {rt : StartRule.Runtime} {a : Bytes} {i : Nat}
open CohortCloseDrawInput (Input amount fits)
open CohortCloseDrawRoom (room)
open CohortCloseDrawLimit (decomposed)
open CohortCloseDrawCall (send Moved)
open CohortCloseDrawWrite (post)

def finish (q : CohortCloseWire.Slots) (k : CohortClosePlan.Quote) (g : Ptr) : SolanaM Unit := do
  let src ← loadU64 (dataPtr q.v) 64
  let dst ← loadU64 (dataPtr q.w) 64
  send q k
  FlatDefault.balances q.v q.w (src-amount k) (dst+amount k)
  FlatDefault.room (dataPtr q.i) (dataPtr q.j) (amount k) 0 0 0
  post q k g

def run (q : CohortCloseWire.Slots) (k : CohortClosePlan.Quote) :=
  CohortCloseFunds.draw q.m q.i q.mint q.a q.v q.w q.j q.tok
    (dataPtr q.risk) (dataPtr q.pool) (amount k)

theorem resume (a : Ptr) (f : Ptr → SolanaM Unit) :
    ((pure a : SolanaM Ptr) >>= f) = f a := rfl

theorem group (high : SolanaM Ptr) (guard : Ptr → SolanaM Unit)
    (propose : SolanaM Ptr) (capacity : SolanaM Unit) (f : Ptr → SolanaM Unit) :
    (do guard (← high); let g ← propose; capacity; f g : SolanaM Unit) =
      ((do guard (← high); let g ← propose; capacity; return g : SolanaM Ptr) >>= f) := by
  simp only [GovernRole.assoc,resume]

theorem parts (q : CohortCloseWire.Slots) (k : CohortClosePlan.Quote) :
    run q k = (CohortCloseDrawLimit.before q k >>= finish q k) := by
  exact group (loadU64 (dataPtr q.j) 140)
    (fun x => SolanaM.require (x < 0x8000000000000000) 6013)
    (CohortCloseDrawCharge.charge q k)
    (FlatDefaultPlan.capacity (dataPtr q.pool) (dataPtr q.j) (dataPtr q.w) (amount k))
    (finish q k)

theorem start (im : Input s q b) (hd : header rt b) (sz : k.draw ≤ cap) :
    run q k s = .ok () t ↔ budget b k ∧ ∃ u, send q k s = .ok () u ∧
      (do FlatDefault.balances q.v q.w (word b.v.raw 64-amount k) (word b.w.raw 64+amount k)
          FlatDefault.room (dataPtr q.i) (dataPtr q.j) (amount k) 0 0 0
          post q k (UInt64.ofNat (gross b k)) : SolanaM Unit) u = .ok () t := by
  have a : s.readU64 (dataPtr q.v+64) = word b.v.raw 64 :=
    OwnerRead.wordAt im.v.bytes 64 (Nat.le_trans (by decide : 72 ≤ 165) (width hd).v)
  have c : s.readU64 (dataPtr q.w+64) = word b.w.raw 64 :=
    OwnerRead.wordAt im.w.bytes 64 (Nat.le_trans (by decide : 72 ≤ 165) (width hd).w)
  rw [parts,bind_ok_iff]
  constructor
  · rintro ⟨g,v,first,op⟩
    obtain ⟨ok,rfl,rfl⟩ := (CohortCloseDrawLimit.checked im hd sz).mp first
    rw [finish,load,load,a,c,bind_ok_iff,OwnerContext.one] at op
    exact ⟨ok,op⟩
  · rintro ⟨ok,op⟩
    refine ⟨_,_,(CohortCloseDrawLimit.checked im hd sz).mpr ⟨ok,rfl,rfl⟩,?_⟩
    rw [finish,load,load,a,c,bind_ok_iff,OwnerContext.one]
    exact op

theorem balances (mv : Moved s t q b k) (hd : header rt b) (sz : k.draw ≤ cap)
    (ok : budget b k) :
    FlatDefault.balances q.v q.w (word b.v.raw 64-amount k) (word b.w.raw 64+amount k) t = .ok () t := by
  have l : (word b.v.raw 64-amount k).toNat = source b.cash-k.draw := by
    rw [minus (by rw [wordNat,fits sz];exact Nat.le_trans ok.1 ok.2.2.1),wordNat,fits sz];rfl
  have r : (word b.w.raw 64+amount k).toNat = custody b.cash+k.draw := by
    rw [plus (by rw [wordNat,fits sz];exact (decomposed.mp ok).2.2.2.2),wordNat,fits sz];rfl
  exact FlatDefaultBalances.check (s:=s) (q:=q.cash) (b:=CohortCloseView.rowsOf b) (n:=k.draw)
    ⟨mv.1.source,mv.1.custody,mv.1.keep⟩ (width hd) l r

end Program.CohortCloseDrawRun
