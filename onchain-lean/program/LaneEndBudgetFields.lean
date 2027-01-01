import LaneEndBudgetLog

namespace Program.LaneEndBudgetFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndField LaneEndRule Governance
variable {budget : Raw} {y : State}

theorem sliceEq {x a : Raw} {i n : Nat} (sx : i+n ≤ x.data.length) (sa : i+n ≤ a.data.length)
    (h : read x.data i n = read a.data i n) : field x i n = field a i n := by
  rw [field,field,LaneEndEventWord.slice _ _ _ sx,LaneEndEventWord.slice _ _ _ sa,h]

theorem keyField {x : Raw} {i : Nat} (fit : i+32 ≤ x.data.length) :
    field x i 32 = asBytes (key x i) := by
  rw [field,LaneEndEventWord.slice _ _ _ fit,asBytes,key,BitVec.toNat_ofNat,
    Nat.mod_eq_of_lt (show read x.data i 32 < 2^256 from OwnerDelegate.readBound ..)]

theorem capacity (sz : budget.data.length = 76) (bound : y.assigned < 2^64) :
    (writeBudget budget y).data.length = 76 ∧ field (writeBudget budget y) 52 8 = field budget 52 8 ∧
    field (writeBudget budget y) 60 8 = encode 8 y.assigned := by
  have a : 60+8 ≤ budget.data.length := by omega
  have b : 68+8 ≤ (set budget 60 8 y.assigned).data.length := by rw [len a];omega
  have c : (writeBudget budget y).data.length = 76 := by rw [writeBudget,len b,len a,sz]
  refine ⟨c,sliceEq (by omega) (by omega) ?_,?_⟩
  · rw [writeBudget,same b (.inl (by decide)),same a (.inl (by decide))]
  · rw [field,LaneEndEventWord.slice _ _ _ (by omega),writeBudget,same b (.inl (by decide)),store a bound]

theorem marginPrefix (sz : ma.data.length = 1698) (y : State) {i n : Nat} (endAt : i+n ≤ 83) :
    read (writeMargin ma y).data i n = read ma.data i n := by
  have a : 83+8 ≤ ma.data.length := by omega
  have b : 99+2 ≤ (set ma 83 8 y.money.root).data.length := by rw [len a];omega
  have c : 101+8 ≤ (set (set ma 83 8 y.money.root) 99 2 y.children).data.length :=
    by rw [len b,len a];omega
  rw [writeMargin,same c (.inl (by omega)),same b (.inl (by omega)),same a (.inl endAt)]

theorem book (sz : lane.data.length = 191) (out : (writeLane lane y).data.length = 191)
    (id : key lane 46 = pos.account.key) (seq : y.laneSeq < 2^64)
    (flag : y.active < 256) (limit : y.baseLimit < 2^64) (held : y.reservedBase = read lane.data 150 8) :
    let l := writeLane lane y
    field l 42 4 = field lane 42 4 ∧ field l 46 32 = asBytes pos.account.key ∧
    field l 166 8 = encode 8 y.laneSeq ∧ byte l 190 = UInt8.ofNat y.active ∧
    field l 142 8 = encode 8 y.baseLimit ∧ field l 150 8 = encode 8 y.reservedBase := by
  have a : 142+8 ≤ lane.data.length := by omega
  have b : 158+8 ≤ (set lane 142 8 y.baseLimit).data.length := by rw [len a];omega
  have c : 166+8 ≤ (set (set lane 142 8 y.baseLimit) 158 8 y.depthEpoch).data.length :=
    by rw [len b,len a];omega
  have d : 190+1 ≤ (set (set (set lane 142 8 y.baseLimit) 158 8 y.depthEpoch) 166 8 y.laneSeq).data.length :=
    by rw [len c,len b,len a];omega
  refine ⟨sliceEq (by omega) (by omega) ?_,?_,?_,?_,?_,?_⟩
  · rw [writeLane,same d (.inl (by decide)),same c (.inl (by decide)),same b (.inl (by decide)),same a (.inl (by decide))]
  · rw [keyField (by omega),← id,key,key,writeLane,same d (.inl (by decide)),same c (.inl (by decide)),
      same b (.inl (by decide)),same a (.inl (by decide))]
  · rw [field,LaneEndEventWord.slice _ _ _ (by omega),writeLane,same d (.inl (by decide)),store c seq]
  · rw [byte,writeLane,store d flag]
  · rw [field,LaneEndEventWord.slice _ _ _ (by omega),writeLane,same d (.inl (by decide)),same c (.inl (by decide)),
      same b (.inl (by decide)),store a limit]
  · rw [held,field,LaneEndEventWord.slice _ _ _ (by omega),writeLane,same d (.inl (by decide)),same c (.inl (by decide)),
      same b (.inl (by decide)),same a (.inr (by decide))]

variable {prior seq : Nat} {ledger : LaneEndCredit.Ledger} {k : Bool}

theorem matchesHost (slot : Ptr) (ok : settle (initial budget ma lane pos prior seq ledger) k = some y)
    (bs : budget.data.length = 76) (ms : ma.data.length = 1698) (ls : lane.data.length = 191)
    (ms' : (writeMargin ma y).data.length = 1698) (ls' : (writeLane lane y).data.length = 191)
    (id : key lane 46 = pos.account.key) :
    LaneEndBudgetLog.payload slot (writeBudget budget y) (writeMargin ma y) (writeLane lane y) =
      LaneEndEvents.budgetEvent slot budget ma lane pos y := by
  have bound : y.assigned < 2^64 := Nat.lt_of_le_of_lt (LaneEndEffect.budget ok).2.2.2
    (OwnerDelegate.readBound budget.data 60 8)
  have flag : y.active < 256 := by
    obtain ⟨_,_,_,_,rfl⟩ := decision.mp ok
    simp only [changed];split <;> decide
  have lim : y.baseLimit < 2^64 := by
    obtain ⟨_,_,_,_,rfl⟩ := decision.mp ok
    cases k
    · exact OwnerDelegate.readBound lane.data 142 8
    · exact Nat.zero_lt_succ _
  obtain ⟨_,risk,avail⟩ := capacity bs bound
  obtain ⟨market,pk,rev,active,base,reserved⟩ := book ls ls' id (checked ok).2.2.2.2.2.2.2
    flag lim (LaneEndEffect.claims ok).2.2.2.2.2.2.2
  have domain : field (writeMargin ma y) 10 32 = field ma 10 32 :=
    sliceEq (by omega) (by omega) (marginPrefix ms y (by decide))
  have first : encode 8 LaneEndBudgetHeader.tag.toNat ++ [7] = [214,121,107,171,3,198,98,182,7] := rfl
  rw [LaneEndBudgetLog.payload,first,domain,market,pk,rev,risk,active,base,reserved,avail,
    LaneEndEvents.budgetEvent,(LaneEndEffect.capital ok).2.2.1]
  rfl

end Program.LaneEndBudgetFields
