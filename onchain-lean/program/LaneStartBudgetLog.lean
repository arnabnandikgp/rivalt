import LaneEndBudgetLog
import LaneStartPosition

namespace Program.LaneStartBudgetLog
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts Governance EventBuffer FundBuffer
variable {b r m p : Ptr} {xs ys : Bytes} {cap n : Nat}

open LaneEndBudgetHeader LaneEndEventWord
variable {l a : Ptr} {budget : Raw}

def payload (slot amount : Ptr) (budget ma lane : Raw) :=
  encode 8 tag.toNat ++ [7] ++ encode 8 slot.toNat ++ field ma 10 32 ++ field lane 42 4 ++
    asBytes lane.account.key ++ field lane 46 32 ++ field lane 166 8 ++ field budget 52 8 ++
    [byte lane 190] ++ field lane 142 8 ++ field lane 150 8 ++ encode 8 amount.toNat ++ field budget 60 8

def body (q b m lane amount : Ptr) : SolanaM Unit := do
  let e := q+16
  let l := AccountView.dataPtr lane
  memcpy (e+17) (m+10) 32
  memcpy (e+49) (l+42) 4
  memcpy (e+53) (AccountView.keyPtr lane) 32
  memcpy (e+85) (l+46) 32
  (do storeU64 e 117 (← loadU64 l 166))
  (do storeU64 e 125 (← loadU64 b 52))
  (do storeU8 e 133 (← loadU8 l 190))
  (do storeU64 e 134 (← loadU64 l 142))
  (do storeU64 e 142 (← loadU64 l 150))
  storeU64 e 150 amount
  (do storeU64 e 158 (← loadU64 b 60))
  sysLogData q 1

theorem parts (b m a amount : Ptr) :
    LaneStart.logBudget b m a amount = (do
      let q ← header 184 166 tag
      writeSlot q
      body q b m a amount) := by
  simp only [LaneStart.logBudget,header,body,writeSlot,Owner.seed,GovernRole.assoc,
    CreateInvoke.pureBind,tag,UInt64.zero_add]

theorem run (amount : Ptr) (h : LaneEndBudgetLog.Inputs s b m a budget ma lane) :
    ∃ t, LaneStart.logBudget b m a amount s = .ok () t ∧
      GovernEmit.Emits s t (payload s.slot amount budget ma lane) := by
  have ms := h.ms
  have ls := h.ls
  have bs := h.bs
  let q := s.stackSp-184
  obtain ⟨t,s0,first,stamp,b0⟩ := LaneEndBudgetHeader.clock h.room h.below h.align
  obtain ⟨s1,op1,b1⟩ := b0.field h.margin 10 32 (by omega)
  obtain ⟨s2,op2,b2⟩ := b1.field h.book 42 4 (by omega)
  obtain ⟨s3,op3,b3⟩ := b2.copy h.laneKey 32 (width ..)
  obtain ⟨s4,op4,b4⟩ := b3.field h.book 46 32 (by omega)
  obtain ⟨s5,op5,b5⟩ := b4.word h.book 166 (by omega)
  obtain ⟨s6,op6,b6⟩ := b5.word h.capacity 52 (by omega)
  obtain ⟨s7,op7,b7⟩ := flag b6 h.book ls
  obtain ⟨s8,op8,b8⟩ := b7.word h.book 142 (by omega)
  obtain ⟨s9,op9,b9⟩ := b8.word h.book 150 (by omega)
  obtain ⟨s10,op10,b10⟩ := putWord b9 amount
  obtain ⟨s11,op11,b11⟩ := b10.word h.capacity 60 (by omega)
  have final : Prefix 184 s s11 q (descriptor q 166 ++ payload s.slot amount budget ma lane) 166 := by
    simp only [payload,field,List.append_assoc]
    simp only [headerBytes,List.append_assoc] at b11
    exact b11
  have len := final.length
  rw [List.length_append,show (descriptor q 166).length = 16 by simp [descriptor,width]] at len
  have last := finishAt 166 (by decide) final.frame (by change _ = 166;omega)
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.frame.trace,final.frame.keeps⟩
  rw [parts,MakerClock.bind first,MakerClock.bind stamp]
  unfold body
  refine (bind_ok_iff ..).mpr ⟨(),_,op1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op6,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op7,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op8,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op9,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op10,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op11,?_⟩
  exact last

end Program.LaneStartBudgetLog
