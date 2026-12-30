import TickBody

namespace Program.TickExit
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage WideMemory TickCell
open TickPatch TickStore TickDelta TickCounter TickInspect TickPost TickBody

/-! The removal gate requires a live cell at the requested generation,
enough exact cash and independently enough whole-atom cash. -/
def applyExit (a m p : Ptr) : SolanaM Unit := do
  let count ← loadU32 p 0
  SolanaM.require (count > 0 && (← loadU64 p 4) == (← loadU64 m 19) &&
    !(← Wide.less (p+44) (m+59))) 6023
  let off := (← loadU8 m 10).toUInt64
  SolanaM.require (off < 64) 6021
  let atWhole := a+3881+8*off
  let before ← loadU64 atWhole 0
  let cash ← loadU64 m 75
  SolanaM.require (cash <= before) 6013
  mutate a p m atWhole off (count-1) (before-cash) false (count == 1) none

theorem group (a b : SolanaM Unit) (load : SolanaM Ptr) (put : Ptr → SolanaM Unit)
    (clear : Bool) (x y z rest : SolanaM Unit) :
    (((do
        a
        b
        if clear then put (← load)) >>= fun _ => (do x; y; z)) >>= fun _ => rest) = (do
      a
      b
      if clear then put (← load)
      x
      y
      z
      rest : SolanaM Unit) := by
  cases clear <;> simp only [GovernRole.assoc,CreateInvoke.pureBind,Bool.false_eq_true,ite_false,ite_true]

theorem tail (a p m dest off : Ptr) (count : UInt32) (whole : Ptr) (clear : Bool) :
    mutate a p m dest off count whole false clear none = (do
      storeU32 p 0 count
      storeU64 dest 0 whole
      if clear then storeU64 a 33 ((← loadU64 a 33) &&& ((0xffffffffffffffff : Ptr) - (1 <<< off)))
      Wide.sub (p+12) (p+12) (m+27)
      Wide.sub (p+28) (p+28) (m+43)
      Wide.sub (p+44) (p+44) (m+59)
      Tick.consistent p m
      Tick.backed p whole
      let _ ← Tick.envelope p
      return () : SolanaM Unit) := by
  exact group (storeU32 p 0 count) (storeU64 dest 0 whole) (loadU64 a 33)
    (fun bits => storeU64 a 33 (bits &&& ((0xffffffffffffffff : Ptr) - (1 <<< off))))
    clear (Wide.sub (p+12) (p+12) (m+27)) (Wide.sub (p+28) (p+28) (m+43))
    (Wide.sub (p+44) (p+44) (m+59)) (finish p m whole none)

theorem parts (a m : Ptr) :
    Tick.depart a m = (Tick.cellAt a m >>= fun p => applyExit a m p) := by
  simp only [Tick.depart,applyExit,tail]

def admit (c : Venue.Tick.Cell) (x : Venue.Tick.Member) (g : Nat) :=
  0 < c.count ∧ c.generation = g ∧ x.cash ≤ c.cash ∧ x.cash/Portfolio.unit ≤ c.whole

def stores (s : SvmState) (a m : Ptr) (i : Nat) :=
  let p := ptr a i
  let n := s.readU32 p
  mutate a p m (wholeAt a i) (UInt64.ofNat i) (n-1)
    (s.readU64 (wholeAt a i) - s.readU64 (m+75)) false (n == 1) none

variable {s t : SvmState} {a m : Ptr} {i : Nat} {raw : Raw} {x : Venue.Tick.Member}

theorem guards (h : AtCell s a m i raw x) (t : SvmState) :
    applyExit a m (ptr a i) s = .ok () t ↔
      admit (entry raw i) x (s.readU64 (m+19)).toNat ∧ stores s a m i s = .ok () t := by
  let p := ptr a i
  let w := s.readU64 (wholeAt a i)
  let c := entry raw i
  have eq : cell s p w = c := TickCell.decoded h.data h.size h.off
  have cash : (value s (p+44) : Int) = c.cash := congrArg (fun y => y.cash) eq
  have num : (s.readU32 p).toNat = c.count := congrArg Venue.Tick.Cell.count eq
  have gen : (s.readU64 (p+4)).toNat = c.generation := congrArg Venue.Tick.Cell.generation eq
  have whole : (w.toNat : Int) = c.whole := congrArg Venue.Tick.Cell.whole eq
  have amt : (value s (m+59) : Int) = x.cash := by
    have ok := h.limits.funds
    rw [h.member.cash,FundSigned.cast,Int.emod_eq_of_lt ok.1 (by omega)]
  have pass : (s.readU32 p > 0 && s.readU64 (p+4) == s.readU64 (m+19) &&
      !decide (value s (p+44) < value s (m+59))) = true ↔
      0 < c.count ∧ c.generation = (s.readU64 (m+19)).toNat ∧ x.cash ≤ c.cash := by
    simp only [Bool.and_eq_true,decide_eq_true_eq,gt_iff_lt,beq_iff_eq,UInt32.lt_iff_toNat_lt,
      UInt32.toNat_zero,num,← UInt64.toNat_inj,gen,Bool.not_eq_true',decide_eq_false_iff_not]
    omega
  have pay : s.readU64 (m+75) ≤ w ↔ x.cash/Portfolio.unit ≤ c.whole := by
    rw [UInt64.le_iff_toNat_le,← h.whole,← whole];omega
  have small : UInt64.ofNat i < 64 := by
    have off := h.off
    rw [UInt64.lt_iff_toNat_lt,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)];exact off
  have atWord : a+3881+8*UInt64.ofNat i = wholeAt a i := UInt64.add_assoc ..
  rw [applyExit,CollectSequence.bind (show loadU32 p 0 s = .ok (s.readU32 p) s by
      simp only [loadU32,rawLoadU32,UInt64.add_zero]),
    CollectSequence.bind (show loadU64 p 4 s = .ok (s.readU64 (p+4)) s by rfl),
    CollectSequence.bind (show loadU64 m 19 s = .ok (s.readU64 (m+19)) s by rfl),
    CollectSequence.bind (WideOperation.less s _ _)]
  by_cases ok : 0 < c.count ∧ c.generation = (s.readU64 (m+19)).toNat ∧ x.cash ≤ c.cash
  · rw [pass.mpr ok,CollectSequence.bind (show SolanaM.require true 6023 s = .ok () s by rfl),
      CollectSequence.bind (show loadU8 m 10 s = .ok (s.readU8 (m+10)) s by rfl),h.index,
      CollectSequence.bind (show SolanaM.require (UInt64.ofNat i < 64) 6021 s = .ok () s by
        rw [decide_eq_true small];rfl),atWord,
      CollectSequence.bind (show loadU64 (wholeAt a i) 0 s = .ok w s by
        simp only [loadU64,rawLoadU64,UInt64.add_zero,w]),
      CollectSequence.bind (show loadU64 m 75 s = .ok (s.readU64 (m+75)) s by rfl)]
    change _ ↔ admit c x _ ∧ _
    rw [admit,and_iff_right ok.1,and_iff_right ok.2.1,and_iff_right ok.2.2]
    simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,decide_eq_true_eq,pay,and_assoc,exists_and_left,
      exists_eq_left]
    rfl
  · rw [Bool.eq_false_iff.mpr (mt pass.mp ok),CollectSequence.refused
      (show SolanaM.require false 6023 s = .err 6023 s by rfl)]
    exact iff_of_false (by simp) (fun z => ok ⟨z.1.1,z.1.2.1,z.1.2.2.1⟩)

end Program.TickExit
