import LaneEndReorder

namespace Program.LaneEndSerialize
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndReorder LaneEndProgress LaneEndChoice LaneEndCounter
open LaneEndRule (changed)
variable {budget : Raw} (prior seq : Nat) (ledger : LaneEndCredit.Ledger)
    (money : LaneEndMoney.Money) (k : Bool)

theorem orderLane {x : Raw} (z : x.data.length = 191) (flag : Nat) :
    LaneEndRevision.updated (set x 190 1 flag) =
      set (set (set x 158 8 (read x.data 158 8+1)) 166 8 (read x.data 166 8+1)) 190 1 flag := by
  have a : (set x 190 1 flag).data.length = 191 := (LaneEndField.len (by omega)).trans z
  have b : (set x 158 8 (read x.data 158 8+1)).data.length = 191 :=
    (LaneEndField.len (by omega)).trans z
  unfold LaneEndRevision.updated next
  rw [LaneEndField.same (by omega) (.inl (by decide)),
    LaneEndField.same (by omega) (.inr (by decide)),
    LaneEndField.same (by omega) (.inl (by decide)),
    swap (i:=158) (j:=190) _ _ (by decide) (by omega),
    swap (i:=166) (j:=190) _ _ (by decide) (by omega)]

theorem laneBytes (z : lane.data.length = 191) :
    laneOut lane k =
      writeLane lane (changed (initial budget ma lane pos prior seq ledger) k money) := by
  cases k
  · simp only [laneOut,retired,Bool.false_eq_true,ite_false,orderLane z,writeLane,changed,initial]
    rw [original (by omega)]
  · have len : (set lane 142 8 0).data.length = 191 := (LaneEndField.len (by omega)).trans z
    simp only [laneOut,ite_true,claim,writeLane,changed,initial]
    rw [swap (i:=142) (j:=190) _ _ (by decide) (by omega),orderLane len,
      LaneEndField.same (by omega) (.inr (by decide)),
      LaneEndField.same (by omega) (.inr (by decide))]

theorem parentBytes (z : ma.data.length = 1698) :
    parentOut (set ma 83 8 money.root) k =
      writeMargin ma (changed (initial budget ma lane pos prior seq ledger) k money) := by
  let a := set ma 83 8 money.root
  have len : a.data.length = 1698 := (LaneEndField.len (by omega)).trans z
  have count : read a.data 99 2 = read ma.data 99 2 := LaneEndField.same (by omega) (.inr (by decide))
  have counter : read a.data 101 8 = read ma.data 101 8 := LaneEndField.same (by omega) (.inr (by decide))
  cases k
  · change next (parent a) 101 =
      set (set a 99 2 (read ma.data 99 2-1)) 101 8 (read ma.data 101 8+1)
    unfold next parent children
    rw [LaneEndField.same (a:=a) (i:=99) (j:=101) (by omega) (.inr (by decide)),counter,count]
  · change next a 101 = set (set a 99 2 (read ma.data 99 2)) 101 8 (read ma.data 101 8+1)
    rw [← count,original (by omega),next,counter]

def emptyCash (pos : Raw) := set (set pos 149 8 0) 45 8 0

theorem generation (z : pos.data.length = 157) :
    read (emptyCash pos).data 129 8 = read pos.data 129 8 := by
  have len : (set pos 149 8 0).data.length = 157 := (LaneEndField.len (by omega)).trans z
  unfold emptyCash
  rw [LaneEndField.same (by omega) (.inr (by decide)),
    LaneEndField.same (by omega) (.inl (by decide))]

theorem positionOrder (z : pos.data.length = 157) (v g : Nat) :
    set (set (emptyCash pos) 44 1 v) 129 8 g =
      set (set (set (set pos 44 1 v) 45 8 0) 129 8 g) 149 8 0 := by
  have first : (set pos 149 8 0).data.length = 157 := (LaneEndField.len (by omega)).trans z
  have second : (set pos 44 1 v).data.length = 157 := (LaneEndField.len (by omega)).trans z
  have third : (set (set pos 44 1 v) 45 8 0).data.length = 157 :=
    (LaneEndField.len (by omega)).trans second
  unfold emptyCash
  rw [swap (i:=44) (j:=45) _ _ (by decide) (by omega),
    swap (i:=44) (j:=149) _ _ (by decide) (by omega),
    swap (i:=45) (j:=149) _ _ (by decide) (by omega),
    swap (i:=129) (j:=149) _ _ (by decide) (by omega)]

theorem posBytes (z : pos.data.length = 157) (active : byte pos 44 = 0)
    (cash : money.lane = 0) (fraction : money.fraction = 0) :
    posOut (emptyCash pos) k =
      writePos pos (changed (initial budget ma lane pos prior seq ledger) k money) := by
  have first : (set pos 149 8 0).data.length = 157 := (LaneEndField.len (by omega)).trans z
  have len : (emptyCash pos).data.length = 157 := (LaneEndField.len (by omega)).trans first
  cases k
  · simp only [posOut,Bool.false_eq_true,ite_false,released,next,closed,writePos,changed,initial,
      Bool.not_false,ite_true,cash,fraction]
    rw [LaneEndField.same (a:=emptyCash pos) (i:=44) (j:=129) (by omega) (.inr (by decide)),
      generation z,positionOrder z]
  · simp only [posOut,ite_true,writePos,changed,initial,Bool.not_true,Bool.false_eq_true,
      ite_false,cash,fraction]
    have value : read pos.data 44 1 = 0 := by
      have eq := congrArg UInt8.toNat active
      rw [byte,UInt8.toNat_ofNat',Nat.mod_eq_of_lt (OwnerDelegate.readBound _ _ 1)] at eq
      exact eq
    have old : read (emptyCash pos).data 44 1 = 0 := by
      rw [emptyCash,LaneEndField.same (by omega) (.inl (by decide)),
        LaneEndField.same (by omega) (.inl (by decide)),value]
    have same : set (emptyCash pos) 44 1 0 = emptyCash pos :=
      old ▸ original (x:=emptyCash pos) (i:=44) (n:=1) (by omega)
    rw [← positionOrder z,same,← generation z,original (by omega)]

end Program.LaneEndSerialize
