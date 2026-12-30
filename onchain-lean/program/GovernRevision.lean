import GovernCopy

/-! Maintenance changes write both margin fields before either counter can
fail. Preserve this order, including the state passed to the log encoder. -/
namespace Program.GovernRevision
open LeanSVM LeanSVM.Verify Venue Venue.CashWire Program.GovernProof

def apart (p : Ptr) (a : Nat) (q : Ptr) (b : Nat) :=
  p.toNat + a ≤ q.toNat ∨ q.toNat + b ≤ p.toNat

structure Layout (m st a : Ptr) : Prop where
  market : (m+81).toNat + 2 ≤ 2^64
  initial : (a+179).toNat + 2 ≤ 2^64
  state : (st+42).toNat + 8 ≤ 2^64
  risk : (a+169).toNat + 8 ≤ 2^64
  counter : (a+230).toNat + 8 ≤ 2^64
  revMarket : apart (st+42) 8 (m+81) 2
  revRisk : apart (st+42) 8 (a+179) 2
  seqMarket : apart (a+230) 8 (m+81) 2
  seqRisk : apart (a+230) 8 (a+179) 2
  seqState : apart (a+230) 8 (st+42) 8
  seqRev : apart (a+230) 8 (a+169) 8

def terms (s : SvmState) (m a : Ptr) (bps : UInt16) :=
  (s.writeU16 (m+81) bps).writeU16 (a+179) bps

def revisions (s : SvmState) (st a n next : Ptr) :=
  (s.writeU64 (st+42) n).writeU64 (a+169) next

theorem keepRev (s : SvmState) (m st a : Ptr) (h : Layout m st a) (bps : UInt16) :
    (terms s m a bps).readU64 (st+42) = s.readU64 (st+42) := by
  rw [terms,MemBytes.readU64_writeU16_disj _ _ _ _ h.initial h.state h.revRisk,
    MemBytes.readU64_writeU16_disj _ _ _ _ h.market h.state h.revMarket]

theorem keepSeq (s : SvmState) (m st a : Ptr) (h : Layout m st a) (bps : UInt16) (n next : Ptr) :
    (revisions (terms s m a bps) st a n next).readU64 (a+230) = s.readU64 (a+230) := by
  rw [revisions,terms,MemBytes.readU64_writeU64_disj _ _ _ _ h.risk h.counter h.seqRev,
    MemBytes.readU64_writeU64_disj _ _ _ _ h.state h.counter h.seqState,
    MemBytes.readU64_writeU16_disj _ _ _ _ h.initial h.counter h.seqRisk,
    MemBytes.readU64_writeU16_disj _ _ _ _ h.market h.counter h.seqMarket]

def permitted (s : SvmState) (m st a ix : Ptr) : Bool :=
  let rev := s.readU64 (ix+8)
  let previous := s.readU16 (m+81)
  let bps := s.readU16 (ix+16)
  let im := s.readU16 (m+79)
  s.readU8 (st+50) == 2 && s.readU64 (st+42) == rev &&
    s.readU64 (a+169) == rev && s.readU16 (a+177) == im && s.readU16 (a+179) == previous &&
    s.readU64 (a+230) != 0 && s.readU8 (a+213) == 0 && bps != previous &&
    bps < 10000 && bps ≤ im

theorem revisionStep (s : SvmState) (m st a ix : Ptr) (h : Layout m st a) :
    Govern.revise m st a ix s =
    if permitted s m st a ix then
      let t := terms s m a (s.readU16 (ix+16))
      match Transfer.next (s.readU64 (st+42)) with
      | none => .err 6010 t
      | some n =>
        let u := revisions t st a n (s.readU64 (ix+8)+1)
        match Transfer.next (s.readU64 (a+230)) with
        | none => .err 6010 u
        | some seq =>
          Govern.event m st a (s.readU64 (ix+8)) (s.readU16 (m+81)) (u.writeU64 (a+230) seq)
    else .err 6007 s := by
  have rev := keepRev s m st a h (s.readU16 (ix+16))
  have seq := keepSeq s m st a h (s.readU16 (ix+16))
  unfold revisions at seq
  unfold terms at rev seq
  by_cases pass : permitted s m st a ix = true <;>
    unfold permitted at pass ⊢ <;>
    simp only [Govern.revise,Bind.bind,SolanaM.bind,loadU16,rawLoadU16,loadU64,rawLoadU64,
      loadU8,rawLoadU8,storeU16,rawStoreU16,storeU64,rawStoreU64,SolanaM.require,pass,
      Bool.false_eq_true,ite_true,ite_false,SolanaM.pure,SolanaM.fail,OwnerProof.bumpStep,rev]
  · cases Transfer.next (s.readU64 (st+42))
    · rfl
    · simp only [seq]
      cases Transfer.next (s.readU64 (a+230)) <;> rfl

def EventLayout (sp m : Ptr) : Prop :=
  let p := sp - 104 - 40
  let dst := sp - 104 + 16 + 17
  p ≠ 0 ∧ p.toNat < ACC_MEM_LO.toNat ∧ p.toNat % 8 = 0 ∧
    ((m+10).toNat + 36 ≤ dst.toNat ∨ dst.toNat + 36 ≤ (m+10).toNat) ∧
    dst.toNat + 36 ≤ 2^64 ∧ (m+10).toNat + 36 ≤ 2^64

theorem eventEmitted (s : SvmState) (m st a rev : Ptr) (prev : UInt16)
    (frame : EventLayout s.stackSp m) :
    ∃ post log, Govern.event m st a rev prev s = .ok () post ∧ post.logs = s.logs ++ [log] := by
  let p := s.stackSp - 104 - 40
  let dst := s.stackSp - 104 + 16 + 17
  obtain ⟨notZero,below,aligned,away,toFit,fromFit⟩ := frame
  have valid : ((p.toNat ≥ ACC_MEM_LO.toNat) || p.toNat % 8 != 0) = false := by
    change p.toNat % 8 = 0 at aligned
    change p.toNat < ACC_MEM_LO.toNat at below
    simp [aligned,below]
  have nonzero : (p == 0) = false := by exact beq_eq_false_iff_ne.mpr notZero
  have sep : (dst.toNat + 36 ≤ (m+10).toNat || (m+10).toNat + 36 ≤ dst.toNat) = true := by
    simp only [Bool.or_eq_true,decide_eq_true_eq]; exact away.symm
  change dst.toNat + 36 ≤ 2^64 at toFit
  have copy (u : SvmState) : memcpy dst (m+10) 36 u =
      .ok () {u with mem := memCopyBytes u.mem dst (m+10) 36} := by
    simp only [memcpy,sysMemcpy,show (36:UInt64).toNat = 36 by rfl,sep,
      decide_eq_true toFit,decide_eq_true fromFit]
    rfl
  have clock (u : SvmState) : ∃ v, getClock p u = .ok 0 v ∧ v.logs = u.logs := by
    simp only [getClock,sysGetClock,nonzero,valid,Bool.false_eq_true,ite_false]
    exact ⟨_,rfl,rfl⟩
  let buf := s.stackSp - 104
  let e := buf + 16
  let first := {s with stackSp := buf}
  let header := (((first.writeU64 buf e).writeU64 (buf+8) 81).writeU64 e
    0x0c421b9c39f113d8).writeU8 (e+8) 7
  obtain ⟨v,c,vl⟩ := clock {header with stackSp := p}
  have top : stackAlloc 104 s = .ok buf first := rfl
  have tick : stackAlloc 40 header = .ok p {header with stackSp := p} := rfl
  have get : getClockSlot header = .ok (v.readU64 p) v := by
    simp only [getClockSlot,Bind.bind,SolanaM.bind,tick,c]
    rfl
  have h : Govern.event m st a rev prev s = (do
        storeU64 e 9 (v.readU64 p)
        memcpy dst (m+10) 36
        storeU64 e 53 rev
        storeU64 e 61 (← loadU64 st 42)
        storeU64 e 69 (← loadU64 a 230)
        storeU16 e 77 prev
        storeU16 e 79 (← loadU16 m 81)
        sysLogData buf 1 : SolanaM Unit) v := by
    simp only [Govern.event,Bind.bind,SolanaM.bind,top,storeU64,rawStoreU64,storeU8,rawStoreU8,UInt64.add_zero]
    unfold header e at get
    rw [get]
  rw [h]
  simp only [Bind.bind,SolanaM.bind,storeU64,rawStoreU64,copy,loadU64,rawLoadU64,
    loadU16,rawLoadU16,storeU16,rawStoreU16,sysLogData]
  exact ⟨_,_,rfl,congrArg (fun xs => xs ++ [_]) vl⟩

theorem revisionAccepts (s : SvmState) (m st a ix : Ptr) (h : Layout m st a)
    (frame : EventLayout s.stackSp m) :
    Success (Govern.revise m st a ix s) ↔ permitted s m st a ix = true ∧
      ∃ x y : UInt64, x.toNat = (s.readU64 (st+42)).toNat + 1 ∧
        y.toNat = (s.readU64 (a+230)).toNat + 1 := by
  rw [revisionStep s m st a ix h]
  simp only [Success,← Transfer.next_iff]
  cases permitted s m st a ix
  · simp
  · cases Transfer.next (s.readU64 (st+42))
    · simp
    · next n =>
      cases Transfer.next (s.readU64 (a+230))
      · simp
      · next q =>
        let u := revisions (terms s m a (s.readU16 (ix+16))) st a n (s.readU64 (ix+8)+1)
        obtain ⟨post,log,he,_⟩ := eventEmitted (u.writeU64 (a+230) q) m st a
          (s.readU64 (ix+8)) (s.readU16 (m+81)) frame
        constructor
        · exact fun _ => ⟨rfl,n,q,rfl,rfl⟩
        · exact fun _ => ⟨post,he⟩

structure Image (s : SvmState) (m st a ix : Ptr) (market state risk : Raw) (xs : Wire.Bytes) : Prop where
  current : s.readU8 (st+50) = byte state 50
  revision : s.readU64 (st+42) = word state 42
  expected : s.readU64 (ix+8) = UInt64.ofNat (Wire.read xs 8 8)
  previous : (s.readU16 (m+81)).toNat = Wire.read market.data 81 2
  initial : (s.readU16 (m+79)).toNat = Wire.read market.data 79 2
  riskRev : s.readU64 (a+169) = word risk 169
  riskInitial : (s.readU16 (a+177)).toNat = Wire.read risk.data 177 2
  riskPrevious : (s.readU16 (a+179)).toNat = Wire.read risk.data 179 2
  counter : s.readU64 (a+230) = word risk 230
  hold : s.readU8 (a+213) = byte risk 213
  requested : (s.readU16 (ix+16)).toNat = Wire.read xs 16 2

theorem signedRevision {s : SvmState} {m st a ix : Ptr} {market state risk : Raw} {xs : Wire.Bytes}
    (slot : Nat) (h : Layout m st a) (frame : EventLayout s.stackSp m)
    (im : Image s m st a ix market state risk xs) :
    Success (Govern.revise m st a ix s) ↔
      ∃ z, Governance.revise slot market state risk (UInt64.ofNat (Wire.read xs 8 8))
        (Wire.read xs 16 2) = some z := by
  rw [revisionAccepts s m st a ix h frame]
  have nonzero : word risk 230 ≠ 0 ↔ 0 < word risk 230 := by
    rw [Ne,← UInt64.toNat_inj,UInt64.lt_iff_toNat_lt,UInt64.toNat_zero]
    omega
  have ten : (10000:UInt16).toNat = 10000 := rfl
  simp only [permitted,Governance.maintenance,Bool.and_eq_true,beq_iff_eq,bne_iff_ne,
    im.revision,im.expected,im.riskRev,im.current,im.counter,im.hold,nonzero,decide_eq_true_eq,
    UInt16.lt_iff_toNat_lt,UInt16.le_iff_toNat_le,ten]
  simp only [Ne,← UInt16.toNat_inj,im.previous,im.initial,im.riskInitial,im.riskPrevious,im.requested]
  constructor
  · rintro ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨live,rev⟩,fresh⟩,init⟩,prev⟩,seq⟩,free⟩,diff⟩,lt⟩,le⟩,x,y,hx,hy⟩
    rw [rev] at hx
    exact ⟨_,live,rev,fresh,init,prev,seq,free,diff,lt,le,x,y,hx,hy,rfl⟩
  · rintro ⟨_,live,rev,fresh,init,prev,seq,free,diff,lt,le,x,y,hx,hy,_⟩
    rw [← rev] at hx
    exact ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨live,rev⟩,fresh⟩,init⟩,prev⟩,seq⟩,free⟩,diff⟩,lt⟩,le⟩,x,y,hx,hy⟩

end Program.GovernRevision
