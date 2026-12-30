import TickStamp

namespace Program.TickEnter
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage TickCell
open TickPatch TickStore TickDelta TickCounter TickInspect TickPost TickBody TickGeneration

def place (a p m cap : Ptr) (count : UInt32) : SolanaM Unit := do
  let off := (← loadU8 m 10).toUInt64
  SolanaM.require (off < 64) 6021
  let dest := a+3881+8*off
  let whole := (← loadU64 dest 0) + (← loadU64 m 75)
  mutate a p m dest off (count+1) whole true false (some cap)

def enter (a m cap : Ptr) (stay : Bool) (p : Ptr) : SolanaM Unit := do
  let n ← loadU32 p 0
  prepare p m n stay
  place a p m cap n

theorem group (a b : SolanaM Unit) (load : SolanaM Ptr) (c : Ptr → SolanaM Unit)
    (x y z rest : SolanaM Unit) :
    (((do a; b; c (← load)) >>= fun _ => (do x; y; z)) >>= fun _ => rest) = (do
      a; b; c (← load); x; y; z; rest : SolanaM Unit) := by
  simp only [GovernRole.assoc]

theorem tail (a p m dest off : Ptr) (count : UInt32) (whole cap : Ptr) :
    mutate a p m dest off count whole true false (some cap) = (do
      storeU32 p 0 count
      storeU64 dest 0 whole
      storeU64 a 33 ((← loadU64 a 33) ||| (1 <<< off))
      Wide.add (p+12) (p+12) (m+27)
      Wide.add (p+28) (p+28) (m+43)
      Wide.add (p+44) (p+44) (m+59)
      Tick.consistent p m
      Tick.backed p whole
      SolanaM.require ((← Tick.envelope p) <= cap) 6024 : SolanaM Unit) := by
  exact group (storeU32 p 0 count) (storeU64 dest 0 whole)
    (loadU64 a 33) (fun bits => storeU64 a 33 (bits ||| (1 <<< off)))
    (Wide.add (p+12) (p+12) (m+27)) (Wide.add (p+28) (p+28) (m+43))
    (Wide.add (p+44) (p+44) (m+59)) (finish p m whole (some cap))

theorem choose (check bump : SolanaM Unit) (load : SolanaM Ptr) (copy : Ptr → SolanaM Unit)
    (rest : SolanaM Unit) (b : Bool) :
    ((do (do check; if b then bump); copy (← load)) >>= fun _ => rest) = (do
      check
      if b then bump
      copy (← load)
      rest : SolanaM Unit) := by
  cases b <;> simp only [GovernRole.assoc,CreateInvoke.pureBind,Bool.false_eq_true,ite_false,ite_true]

theorem step (a m cap p : Ptr) (n : UInt32) (stay : Bool) :
    (prepare p m n stay >>= fun _ => place a p m cap n) = (do
      SolanaM.require (n < 0xffffffff) 6011
      if n == 0 && !stay then Owner.bump p 4
      storeU64 m 19 (← loadU64 p 4)
      place a p m cap n : SolanaM Unit) := by
  exact choose (SolanaM.require (n < 0xffffffff) 6011) (Owner.bump p 4)
    (loadU64 p 4) (storeU64 m 19) (place a p m cap n) (n == 0 && !stay)

theorem parts (a m cap : Ptr) (stay : Bool) :
    Tick.arrive a m cap stay = (Tick.cellAt a m >>= fun p => enter a m cap stay p) := by
  simp only [Tick.arrive,enter,step]
  simp only [place,tail]

variable {s t : SvmState} {a m : Ptr} {i : Nat} {raw : Raw} {x : Venue.Tick.Member}

theorem started (h : AtCell s a m i raw x) (cap : Ptr) (stay : Bool) :
    let p := ptr a i
    let c := entry raw i
    let w := stamped s p m c x stay
    enter a m cap stay p s = .ok () t ↔
      accept (join c x stay) ∧ place a p m cap (s.readU32 p) w = .ok () t := by
  have eq := TickCell.decoded h.data h.size h.off
  have num : (s.readU32 (ptr a i)).toNat = (entry raw i).count :=
    congrArg Venue.Tick.Cell.count eq
  have gen : (s.readU64 (ptr a i+4)).toNat = (entry raw i).generation :=
    congrArg Venue.Tick.Cell.generation eq
  dsimp only
  rw [enter,CollectSequence.bind (show loadU32 (ptr a i) 0 s = .ok (s.readU32 (ptr a i)) s by
    simp only [loadU32,rawLoadU32,UInt64.add_zero])]
  simp only [bind_ok_iff,OwnerContext.one,prepared num gen m x stay,and_assoc,exists_and_left,
    exists_eq_left]

theorem placed (h : AtCell s a m i raw x) (cap : Ptr) (stay : Bool)
    (ok : accept (join (entry raw i) x stay)) :
    let p := ptr a i
    let c := entry raw i
    let w := stamped s p m c x stay
    place a p m cap (s.readU32 p) w =
      mutate a p m (wholeAt a i) (UInt64.ofNat i) (s.readU32 p+1)
        (s.readU64 (wholeAt a i) + s.readU64 (m+75)) true false (some cap) w := by
  have eq := TickCell.decoded h.data h.size h.off
  have gen : (s.readU64 (ptr a i+4)).toNat = (entry raw i).generation :=
    congrArg Venue.Tick.Cell.generation eq
  obtain ⟨_,slot,_,top,off⟩ := layout h.data h.size h.off
  have sep := h.sep
  have res := TickStamp.result (m := m) gen ok (by omega) (by omega)
  have fields := TickStamp.preserved h res
  have small : UInt64.ofNat i < 64 := by
    rw [UInt64.lt_iff_toNat_lt,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)];exact off
  let w := stamped s (ptr a i) m (entry raw i) x stay
  have atWord : a+3881+8*UInt64.ofNat i = wholeAt a i := UInt64.add_assoc ..
  dsimp only
  rw [place,CollectSequence.bind (show loadU8 m 10 w = .ok (w.readU8 (m+10)) w by rfl),
    fields.index,CollectSequence.bind (show SolanaM.require (UInt64.ofNat i < 64) 6021 w = .ok () w by
      rw [decide_eq_true small];rfl),atWord,
    CollectSequence.bind (show loadU64 (wholeAt a i) 0 w = .ok (s.readU64 (wholeAt a i)) w by
      simp only [loadU64,rawLoadU64,UInt64.add_zero,w,fields.before]),
    CollectSequence.bind (show loadU64 m 75 w = .ok (s.readU64 (m+75)) w by
      simp only [loadU64,rawLoadU64,w,fields.whole])]

end Program.TickEnter
