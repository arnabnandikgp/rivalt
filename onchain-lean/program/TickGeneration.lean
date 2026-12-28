import TickDeparture

namespace Program.TickGeneration
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage WideMemory TickCell
open TickPatch TickStore TickDelta TickCounter TickInspect TickPost TickBody

/-! Only an empty destination entered from elsewhere advances its
generation. The saved word is always copied from that cell. -/
def advance (p : Ptr) (n : UInt32) (stay : Bool) : SolanaM Unit := do
  SolanaM.require (n < 0xffffffff) 6011
  if n == 0 && !stay then Owner.bump p 4

def prepare (p m : Ptr) (n : UInt32) (stay : Bool) : SolanaM Unit := do
  advance p n stay
  storeU64 m 19 (← loadU64 p 4)

def accept (d : Venue.Tick.Cell) := d.count < 2^32 ∧ d.generation < 2^64

variable {s t : SvmState} {p m : Ptr} {n : UInt32} {x : Venue.Tick.Member}
    {c : Venue.Tick.Cell} {stay : Bool}

theorem count (n : UInt32) : n < 0xffffffff ↔ n.toNat+1 < 2^32 := by
  rw [UInt32.lt_iff_toNat_lt,show (0xffffffff:UInt32).toNat = 2^32-1 by rfl]
  omega

theorem check (num : n.toNat = c.count) (gen : (s.readU64 (p+4)).toNat = c.generation)
    (x : Venue.Tick.Member) (stay : Bool) (t : SvmState) :
    advance p n stay s = .ok () t ↔ accept (join c x stay) ∧
      t = if c.count = 0 ∧ stay = false then
        s.writeU64 (p+4) (UInt64.ofNat (join c x stay).generation) else s := by
  have cap := (s.readU64 (p+4)).toNat_lt
  have z : n = 0 ↔ c.count = 0 := by rw [← UInt32.toNat_inj,num];rfl
  have step : (n == 0 && !stay) = true ↔ c.count = 0 ∧ stay = false := by
    simp [z]
  by_cases ok : n < 0xffffffff
  · have lim := (count _).mp ok
    rw [advance,CollectSequence.bind (show SolanaM.require (n < 0xffffffff) 6011 s = .ok () s by
      rw [decide_eq_true ok];rfl)]
    by_cases inc : c.count = 0 ∧ stay = false
    · rw [ite_eq_left (step.mpr inc),OwnerProof.bumpStep,ite_eq_left inc]
      have room : (join c x stay).count < 2^32 := by simp only [join];omega
      have eq : (join c x stay).generation = c.generation+1 := by simp [join,inc]
      cases next : Transfer.next (s.readU64 (p+4)) with
      | none =>
        have max : ¬ (join c x stay).generation < 2^64 := by
          intro small
          have pass := (Transfer.next_iff (x := s.readU64 (p+4))
            (y := UInt64.ofNat (join c x stay).generation)).mpr (by
              rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt small,gen,eq])
          rw [next] at pass
          contradiction
        simp [accept,max]
      | some y =>
        have q := Transfer.next_iff.mp next
        have ycap := y.toNat_lt
        have same : UInt64.ofNat (join c x stay).generation = y := by
          rw [eq,← gen,← q,UInt64.ofNat_toNat]
        rw [same]
        simp only [accept,room,true_and,eq,SvmStep.ok.injEq]
        exact ⟨fun h => ⟨by omega,h.symm⟩,fun h => h.2.symm⟩
    · rw [ite_eq_right (mt step.mp inc),ite_eq_right inc]
      have valid : accept (join c x stay) := by
        simp only [accept,join,ite_eq_right inc]
        omega
      simp only [pure_ok_iff,valid,true_and]
  · have bound := mt (count _).mpr ok
    have bad : ¬accept (join c x stay) := fun pass => bound (by rw [num];exact pass.1)
    rw [advance,CollectSequence.refused (show SolanaM.require (n < 0xffffffff) 6011 s =
      .err 6011 s by rw [decide_eq_false ok];rfl)]
    simp [bad]

def bumped (s : SvmState) (p : Ptr) (c : Venue.Tick.Cell) (x : Venue.Tick.Member) (stay : Bool) :=
  if c.count = 0 ∧ stay = false then
    s.writeU64 (p+4) (UInt64.ofNat (join c x stay).generation) else s

def stamped (s : SvmState) (p m : Ptr) (c : Venue.Tick.Cell) (x : Venue.Tick.Member) (stay : Bool) :=
  (bumped s p c x stay).writeU64 (m+19) (UInt64.ofNat (join c x stay).generation)

theorem cellWord (gen : (s.readU64 (p+4)).toNat = c.generation) (x : Venue.Tick.Member) (stay : Bool) :
    (bumped s p c x stay).readU64 (p+4) = UInt64.ofNat (join c x stay).generation := by
  unfold bumped
  split
  · rw [SvmState.readU64_writeU64_same]
  · rename_i no
    simp only [join,ite_eq_right no,← gen,UInt64.ofNat_toNat]

theorem prepared (num : n.toNat = c.count) (gen : (s.readU64 (p+4)).toNat = c.generation)
    (m : Ptr) (x : Venue.Tick.Member) (stay : Bool) (t : SvmState) :
    prepare p m n stay s = .ok () t ↔ accept (join c x stay) ∧ t = stamped s p m c x stay := by
  have first (u : SvmState) : advance p n stay s = .ok () u ↔
      accept (join c x stay) ∧ u = bumped s p c x stay := check num gen x stay u
  simp only [prepare,bind_ok_iff,OwnerContext.one,first,and_assoc,exists_and_left,exists_eq_left,
    loadU64,rawLoadU64,storeU64,rawStoreU64,SvmStep.ok.injEq,exists_eq_left',true_and,
    cellWord gen x stay,stamped,eq_comm (a := t)]

end Program.TickGeneration
