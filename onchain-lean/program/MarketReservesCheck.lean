import MarketReservesHeader

namespace Program.MarketReservesCheck
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesWire (Slots check route run resolve)
open MarketReservesRule (Bundle header distinct)
open MarketReservesHeader (Images Original marker typed token sys)
variable {s t u : SvmState} {p n : Ptr} {rt : StartRule.Runtime} {q : Slots} {b : Bundle}

theorem program (p : Ptr) :
    MarketReserves.program p s = .ok () t ↔ s.mem p = ABI.nonDupMarker ∧ t = s := by
  simp [MarketReserves.program,bind_ok_iff,requireNonDup_ok_iff]
  grind

theorem destinations :
    MarketReserves.destinations q.mint q.auth q.vault q.ins q.fees q.pool s = .ok () t ↔
      s.mem q.mint = ABI.nonDupMarker ∧ s.mem q.auth ≠ 0 ∧ s.mem q.vault = ABI.nonDupMarker ∧
      s.mem q.ins = ABI.nonDupMarker ∧ s.mem q.fees = ABI.nonDupMarker ∧
      s.mem q.pool = ABI.nonDupMarker ∧ t = s := by
  simp [MarketReserves.destinations,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    require_ok_iff,and_assoc]
  grind

theorem original (ok : MarketReservesWire.check q s = .ok () t) : Original s q := by
  simp only [MarketReservesWire.check,MarketReserves.headers,MarketReserves.typed,MarketReserves.programs,bind_ok_iff,
    OwnerContext.one,requireSigner_ok_iff,requireWritable_ok_iff] at ok
  obtain ⟨_,⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,c,_,d,m⟩,_,dest,_,tok,_,sy,_⟩ := ok
  obtain ⟨cfg,rfl⟩ := marker c
  obtain ⟨dom,rfl⟩ := marker d
  obtain ⟨mkt,rfl⟩ := marker m
  obtain ⟨mint,a,v,i,f,p,rfl⟩ := destinations.mp dest
  obtain ⟨k,rfl⟩ := (program _).mp tok
  exact ⟨cfg,dom,mkt,mint,a,v,i,f,p,k,((program _).mp sy).1⟩

theorem programs (im : Images s q rt b) :
    MarketReserves.programs q.mint q.token q.sys s = .ok () t ↔
      b.token.raw.account.key = CreateDomainToken.classic ∧ b.token.raw.executable = true ∧
      b.sys.raw.account.key = 0 ∧ b.sys.raw.executable = true ∧
      b.mint.raw.account.program = CreateDomainToken.classic ∧ b.mint.raw.data.length = 82 ∧ t = s := by
  have lt : b.mint.raw.data.length < 2^64 := by
    have := im.mint.data.1
    have := im.mint.high
    have : 0 < ACC_MEM_LO.toNat := by decide
    omega
  have len := OwnerAdmission.readLength im.mint.info (UInt64.ofNat b.mint.raw.data.length)
    (by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt lt])
  have size : s.readU64 (q.mint+ABI.accDataLenOffset) = 82 ↔ b.mint.raw.data.length = 82 := by
    rw [len,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt lt]
    rfl
  have owner := AccountImage.keyEq im.mint.info.program.bytes.data im.token.info.address.bytes.data
  simp only [MarketReserves.programs,bind_ok_iff,OwnerContext.one,program,
    requireKeyEq_ok_iff,Owner.check,require_ok_iff,AccountView.dataLen,rawLoadU64,
    SvmStep.ok.injEq,beq_iff_eq]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,tok,_,sy,rest⟩
    obtain ⟨k,e,rfl⟩ := (token im.token).mp tok
    obtain ⟨z,x,rfl⟩ := (sys im.sys).mp sy
    obtain ⟨_,⟨own,rfl⟩,_,_,⟨rfl,rfl⟩,width,rfl⟩ := rest
    exact ⟨k,e,z,x,(owner.mp own).trans k,size.mp width,rfl⟩
  · rintro ⟨k,e,z,x,own,width,rfl⟩
    exact ⟨_,⟨im.token.info.marker,rfl⟩,_,⟨im.sys.info.marker,rfl⟩,_,
      (token im.token).mpr ⟨k,e,rfl⟩,_,(sys im.sys).mpr ⟨z,x,rfl⟩,
      _,⟨owner.mpr (own.trans k.symm),rfl⟩,_,_,⟨rfl,rfl⟩,size.mpr width,rfl⟩

/-- The signed layout records compact markers and actual fields at
each original slot. It imposes no signer, owner, version or key value. -/
structure Linked (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  canonical : Original s q ↔ distinct b
  input : Original s q → Images s q rt b

theorem checked (h : Linked s q rt b) :
    MarketReservesWire.check q s = .ok () t ↔ distinct b ∧ header rt b ∧ t = s := by
  constructor
  · intro ok
    have orig := original ok
    have im := h.input orig
    simp only [MarketReservesWire.check,MarketReserves.headers,bind_ok_iff,OwnerContext.one] at ok
    obtain ⟨_,c,_,d,progs⟩ := ok
    obtain ⟨sign,w,cfg,dom,mkt,rfl⟩ := (typed im).mp c
    obtain ⟨_,_,_,_,_,_,rfl⟩ := destinations.mp d
    obtain ⟨k,e,z,x,own,size,rfl⟩ := (programs im).mp progs
    exact ⟨h.canonical.mp orig,⟨sign,w,cfg,dom,mkt,k,e,z,x,own,size⟩,rfl⟩
  · rintro ⟨diff,⟨sign,w,cfg,dom,mkt,k,e,z,x,own,size⟩,rfl⟩
    have im := h.input (h.canonical.mpr diff)
    simp only [MarketReservesWire.check,MarketReserves.headers,bind_ok_iff,OwnerContext.one]
    exact ⟨_,(typed im).mpr ⟨sign,w,cfg,dom,mkt,rfl⟩,_,
      destinations.mpr ⟨im.mint.info.marker,im.marker,im.vault.info.marker,im.ins.info.marker,
        im.fees.info.marker,im.pool.info.marker,rfl⟩,(programs im).mpr ⟨k,e,z,x,own,size,rfl⟩⟩

theorem routed (h : Linked s q rt b) :
    route q n s = .ok () t ↔ distinct b ∧ header rt b ∧ run q n (resolve s q) s = .ok () t := by
  have resolved : MarketReserves.resolve q.auth q.cfg q.domain q.market q.mint s =
      .ok (resolve s q) s := rfl
  rw [route,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,c,rest⟩
    obtain ⟨diff,head,rfl⟩ := (checked h).mp c
    rw [CollectSequence.bind resolved] at rest
    exact ⟨diff,head,rest⟩
  · rintro ⟨diff,head,ok⟩
    refine ⟨s,(checked h).mpr ⟨diff,head,rfl⟩,?_⟩
    rw [CollectSequence.bind resolved]
    exact ok

end Program.MarketReservesCheck
