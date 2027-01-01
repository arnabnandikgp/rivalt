import LaneEndPrior

namespace Program.LaneEndResidualWrites
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndCredit LaneEndField LaneEndFrame LaneEndCounter
variable {m p r prior f n atoms rest : Ptr} {row : Raw}
open LaneEndPrior LaneEndFunding
variable (position : At s p 157 pos) (residual : At s r 100 row)
    (apart : p.toNat+157 ≤ r.toNat) (ok : read row.data 76 16 < unit)

def update (p r rest : Ptr) : SolanaM Unit := do
  Owner.bump r 92
  storeU64 r 76 rest
  storeU64 p 149 0

structure Effect (s t : SvmState) (p r : Ptr) (pos row : Raw) (v : Nat) : Prop where
  position : At t p 157 (drained pos)
  residual : At t r 100 (output row v)
  outside : ∀ j : Ptr, ¬inSpanNat p 157 j → ¬inSpanNat r 100 j → t.mem j = s.mem j
  quiet : traceOf t = traceOf s
  depth : t.stackSp = s.stackSp

theorem stable (p r rest : Ptr) : CollectLogLevel.Stable (update p r rest) := by
  unfold update Owner.bump
  repeat' first
    | exact LaneEndLevel.guardLevel _ _
    | (refine CollectLogLevel.bind ?_ ?_)
    | (intro s x t h; cases h; rfl)
    | intro _

include residual in
theorem exhausted (bad : ¬ fits row 92) :
    update p r rest s = .err 6010 s := by
  rcases bump residual (i:=92) (by decide) with ⟨yes,_⟩|⟨_,no⟩
  · contradiction
  · unfold update
    exact fail no _

include residual position apart ok in
theorem written (yes : fits row 92) (rest : Ptr) :
    ∃ t, update p r rest s = .ok () t ∧ Effect s t p r pos row rest.toNat := by
  obtain ⟨_,u,run,counter⟩ := (bump residual (i:=92) (by decide)).resolve_right (fun h => h.1 yes)
  have out := LaneEndPrior.write residual ok counter rest
  have size := (fields residual.size yes rest).1
  have original := preserve position out size (.inl apart)
  have room := original.size
  have clear := StoreImage.word original.image 149 0 (by omega)
  have len : (drained pos).data.length = 157 :=
    (LaneEndField.len (a:=pos) (by omega)).trans room
  have cleared : StoreImage.Updated _ _ p (drained pos).data := clear
  have keep := preserve (At.mk out.data size) cleared len (.inr apart)
  have done : update p r rest s = .ok ()
      ((u.writeU64 (r+76) rest).writeU64 (p+149) 0) := by
    change Owner.bump r 92 s = .ok () u at run
    rw [update,MakerClock.bind run]
    rfl
  refine ⟨_,done,⟨cleared.data,len⟩,keep,?_,cleared.quiet.trans out.quiet,stable _ _ _ _ _ _ done⟩
  intro j np nr
  exact (cleared.frame j (by rw [len];exact np)).trans (out.frame j (by rw [size];exact nr))

end Program.LaneEndResidualWrites
