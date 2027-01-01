import LaneEndPrincipal

namespace Program.LaneEndSteps
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire LaneEndCredit
variable {s t : SvmState} {m l amount : Ptr} {ma cash : Raw}

def budget (b l : Ptr) : SolanaM Unit := do
  if (← loadU8 l 190) == 1 then
    let cap ← loadU64 l 142
    let assigned ← loadU64 b 60
    SolanaM.require (cap <= assigned) 6010
    Owner.bump b 68
    storeU64 b 60 (assigned-cap)

def keepClaim (l : Ptr) : SolanaM Unit := do
  storeU8 l 190 2
  storeU64 l 142 0

def retire (m l p : Ptr) : SolanaM Unit := do
  let children ← loadU16 m 99
  SolanaM.require (children > 0) 6010
  storeU16 m 99 (children-1)
  storeU8 l 190 0
  storeU8 p 44 1
  Owner.bump p 129

def revisions (m l : Ptr) : SolanaM Unit := do
  Owner.bump m 101
  Owner.bump l 158
  Owner.bump l 166

theorem advance (b m l p : Ptr) (k : Bool) :
    LaneEnd.advance b m l p k = (do
      budget b l
      if k then keepClaim l else retire m l p
      revisions m l) := by
  unfold LaneEnd.advance budget keepClaim retire revisions
  rw [GovernRole.assoc]
  congr 1
  funext live
  cases k <;> cases h : live == 1 <;>
    simp only [ite_true,Bool.false_eq_true,ite_false,GovernRole.assoc] <;> rfl

def finish (b ma lane pos n : Ptr) : SolanaM Unit := do
  if n > 0 then Owner.emit ma pos ma n 2
  LaneEnd.logBudget b (AccountView.dataPtr ma) lane

def tail (b ma lane pos : Ptr) (k : Bool) : SolanaM Unit := do
  let p := AccountView.dataPtr pos
  let m := AccountView.dataPtr ma
  let l := AccountView.dataPtr lane
  let n ← loadU64 p 45
  LaneEndPrincipal.move m p
  LaneEnd.advance b m l p k
  finish b ma lane pos n

theorem join (s : SvmState) (b ma lane pos : Ptr) (k : Bool) :
    tail b ma lane pos k s = (do
      let p := AccountView.dataPtr pos
      let m := AccountView.dataPtr ma
      let l := AccountView.dataPtr lane
      let n ← loadU64 p 45
      if n > 0 then Owner.move (p+45) (m+83) n
      LaneEnd.advance b m l p k
      if n > 0 then Owner.emit ma pos ma n 2
      LaneEnd.logBudget b m lane) s := by
  unfold tail finish LaneEndPrincipal.move
  by_cases h : s.readU64 (AccountView.dataPtr pos + 45) > 0 <;>
    simp only [Bind.bind,SolanaM.bind,loadU64,rawLoadU64,h,ite_true,ite_false] <;>
    cases (Owner.move (AccountView.dataPtr pos+45) (AccountView.dataPtr ma+83) (s.readU64 (AccountView.dataPtr pos+45)) s) <;> rfl

end Program.LaneEndSteps
