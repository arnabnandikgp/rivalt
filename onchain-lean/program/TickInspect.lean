import TickEnvelope

namespace Program.TickInspect
open LeanSVM LeanSVM.Verify Venue WideMemory TickCell TickCellGuard GovernInput
open FundSigned (signed)
open OwnerImage

/-! The two scratch checks never change cell or member data. Returning a
pointer therefore certifies the original cell, including its generation. -/
def valid (c : Venue.Tick.Cell) (q : Int) :=
  Venue.Tick.consistent c = true ∧ direction c q ∧ Venue.Tick.backed c = true ∧
    Venue.Tick.envelope c = true

def signLot (s : SvmState) (m : Ptr) := signed (value s (m+27))

variable {s t : SvmState} {p a m : Ptr} {n : Nat}

theorem reads (fr : Frame s t n) (room : Room s p n) :
    t.readU32 p = s.readU32 p ∧ t.readU64 (p+4) = s.readU64 (p+4) := by
  have top := room.fits
  have lo := room.above
  have j : (p+4).toNat = p.toNat+4 := u64_add_ofNat_toNat_noWrap (k := 4) (by omega)
  exact ⟨MemBytes.readU32_of_mem_eq (by omega) (fun x ge _ => fr.keep x (by omega)),
    MemBytes.readU64_of_mem_eq (by omega) (fun x ge _ => fr.keep x (by omega))⟩

theorem stable (fr : Frame s t n) (room : Room s p n) (w : Ptr) :
    cell t p w = cell s p w := by
  have top := room.fits
  have lo := room.above
  have same (i : Nat) (bound : i ≤ 44) :
      value t (p+UInt64.ofNat i) = value s (p+UInt64.ofNat i) := by
    have h : (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    exact unchanged (by unfold Fits;omega) (fun x ge _ => fr.keep x (by omega))
  obtain ⟨count,g⟩ := reads fr room
  have q : value t (p+12) = value s (p+12) := same 12 (by decide)
  have wt : value t (p+28) = value s (p+28) := same 28 (by decide)
  have cash : value t (p+44) = value s (p+44) := same 44 (by decide)
  rw [cell,count,g,q,wt,cash];rfl

def verify (p m whole : Ptr) : SolanaM Ptr := do
  Tick.consistent p m
  Tick.backed p whole
  let _ ← Tick.envelope p
  return p

theorem checked (room : Room s p 112) (m w : Ptr) :
    ∃ t, Frame s t 112 ∧ ∀ x u, verify p m w s = .ok x u ↔
      valid (cell s p w) (signLot s m) ∧ x = p ∧ u = t := by
  obtain ⟨depth,above,cap⟩ := room
  have first : Room s p 48 := ⟨by omega,above,cap⟩
  obtain ⟨z,fr,debit⟩ := TickBacking.check first w
  have sp := fr.level
  obtain ⟨t,frame,limit⟩ := TickEnvelope.check (s := z) (p := p) ⟨by omega,by omega,cap⟩ w
  have same := stable fr first w
  have size (ok : Venue.Tick.envelope (cell s p w) = true) :
      ∃ res : Ptr, res.toNat = (cell s p w).q.natAbs := by
    have max := (TickProof.envelope _).mp ok
    exact ⟨UInt64.ofNat (cell s p w).q.natAbs,by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]⟩
  refine ⟨t,compose fr frame,?_⟩
  intro x u
  constructor
  · intro op
    obtain ⟨⟨⟩,v,c,rest⟩ := (bind_ok_iff ..).mp op
    obtain ⟨h,dir,rfl⟩ := (consistent s v p m w).mp c
    obtain ⟨⟨⟩,y,d,last⟩ := (bind_ok_iff ..).mp rest
    obtain ⟨b,rfl⟩ := (debit y).mp d
    obtain ⟨res,j,e,out⟩ := (bind_ok_iff ..).mp last
    obtain ⟨env,_,rfl⟩ := (limit res j).mp e
    rw [same] at env
    exact ⟨⟨h,dir,b,env⟩,(pure_ok_iff ..).mp out⟩
  · rintro ⟨⟨h,dir,b,e⟩,hx,hu⟩
    subst x u
    obtain ⟨res,num⟩ := size e
    rw [verify,CollectSequence.bind ((consistent s s p m w).mpr ⟨h,dir,rfl⟩),
      CollectSequence.bind ((debit z).mpr ⟨b,rfl⟩),
      CollectSequence.bind ((limit res t).mpr ⟨by rw [same];exact e,by rw [same];exact num,rfl⟩)]
    rfl

theorem index (s : SvmState) (a m : Ptr) (off : Ptr)
    (id : (s.readU8 (m+10)).toUInt64 = off) (small : off.toNat < 64) :
    Tick.cellAt a m s = (do
      let p := a+41+60*off
      SolanaM.require ((((s.readU64 (a+33)) &&& (1 <<< off)) == 0) == (s.readU32 p == 0)) 6021
      verify p m (s.readU64 (a+(3881+8*off))) : SolanaM Ptr) s := by
  have ok : off < 64 := UInt64.lt_iff_toNat_lt.mpr small
  let p := a+41+60*off
  rw [Tick.cellAt,CollectSequence.bind (show loadU8 m 10 s = .ok (s.readU8 (m+10)) s by rfl),id,
    CollectSequence.bind (show SolanaM.require (off < 64) 6021 s = .ok () s by
      rw [decide_eq_true ok];rfl),
    CollectSequence.bind (show loadU64 a 33 s = .ok (s.readU64 (a+33)) s by rfl),
    CollectSequence.bind (show loadU32 p 0 s = .ok (s.readU32 p) s by
      simp only [loadU32,rawLoadU32,UInt64.add_zero])]
  have no (u : SvmState) (cs : Tick.consistent p m s = .ok () u) : u = s :=
    ((consistent s u p m 0).mp cs).2.2
  dsimp only
  cases b : (((s.readU64 (a+33) &&& (1 <<< off)) == 0) == (s.readU32 p == 0))
  · rw [CollectSequence.refused (show SolanaM.require false 6021 s = .err 6021 s by rfl),
      CollectSequence.refused (show SolanaM.require false 6021 s = .err 6021 s by rfl)]
  · rw [CollectSequence.bind (show SolanaM.require true 6021 s = .ok () s by rfl),
      CollectSequence.bind (show SolanaM.require true 6021 s = .ok () s by rfl),verify]
    cases op : Tick.consistent p m s with
    | err code t => rw [CollectSequence.refused op,CollectSequence.refused op]
    | ok y t =>
      cases y
      have eq := no t op
      subst t
      rw [CollectSequence.bind op,CollectSequence.bind op,CollectSequence.bind
        (show loadU64 a (3881+8*off) s = .ok (s.readU64 (a+(3881+8*off))) s by rfl)]

theorem selected {raw : CashWire.Raw} {i : Nat} (im : BytesAt s a raw.data)
    (sz : raw.data.length = 4393) (above : s.stackSp.toNat ≤ a.toNat) (stack : 112 ≤ s.stackSp.toNat)
    (off : i < 64) (id : s.readU8 (m+10) = UInt8.ofNat i) :
    ∃ t, Frame s t 112 ∧ ∀ x u, Tick.cellAt a m s = .ok x u ↔
      occupied raw i ∧ valid (entry raw i) (signLot s m) ∧ x = ptr a i ∧ u = t := by
  obtain ⟨pos,cap,_,_⟩ := room im sz off
  have endAt := im.fits
  have width : (UInt64.ofNat i).toNat = i := by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have indexEq : (s.readU8 (m+10)).toUInt64 = UInt64.ofNat i := by
    rw [← UInt64.toNat_inj,id,UInt8.toNat_toUInt64,UInt8.toNat_ofNat',width,
      Nat.mod_eq_of_lt (by omega)]
  have mask : (s.readU64 (a+33)).toNat = Wire.read raw.data 33 8 := read64 im 33 (by omega)
  have same := decoded im sz off
  have count : (s.readU32 (ptr a i)).toNat = (entry raw i).count :=
    congrArg Venue.Tick.Cell.count same
  have small : (UInt64.ofNat i).toNat < 64 := by omega
  have guard := bitmap (s.readU64 (a+33)) _ (s.readU32 (ptr a i)) small
  rw [count,mask,width] at guard
  have space : Room s (ptr a i) 112 := ⟨stack,by omega,by omega⟩
  obtain ⟨t,fr,ok⟩ := checked space m (s.readU64 (wholeAt a i))
  refine ⟨_,fr,?_⟩
  intro x u
  rw [index _ _ _ _ indexEq small]
  dsimp only
  unfold ptr at guard
  by_cases bit : occupied raw i
  · rw [guard.mpr bit,CollectSequence.bind
      (show SolanaM.require true 6021 s = .ok () s by rfl),and_iff_right bit]
    have done := ok x u
    rw [same] at done
    exact done
  · rw [Bool.eq_false_iff.mpr (mt guard.mp bit),CollectSequence.refused
      (show SolanaM.require false 6021 s = .err 6021 s by rfl)]
    simp [bit]

end Program.TickInspect
