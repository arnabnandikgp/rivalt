import EventBuffer

namespace Program.OwnerEmit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashEntry OwnerEvents EventBuffer

/-! The event descriptor references an exact 178-byte movement. Build
the payload from the post-movement accounts and the modeled clock. -/

def cashAt (ma x kind : Ptr) := AccountView.dataPtr x + (if ma == x || kind == 3 then 83 else 45)

structure Field (s : SvmState) (p v : Ptr) : Prop where
  above : s.stackSp.toNat ≤ p.toNat
  fits : p.toNat + 8 ≤ 2^64
  value : s.readU64 p = v

/-! The internal and external movements share every field before the amounts. -/
structure Header (s : SvmState) (ma src dst kind : Ptr) (e : Movement) : Prop where
  layout : Layout s
  schema : e.schema = 7
  mode : e.kind = kind.toUInt8
  slot : e.slot = s.slot
  domain : Address.Stored s (AccountView.dataPtr ma+10) e.domain
  name : Address.Stored s (AccountView.dataPtr ma+42) e.owner
  fromKey : Address.Stored s (AccountView.keyPtr src) e.source
  toKey : Address.Stored s (AccountView.keyPtr dst) e.destination
  sequence : Field s (AccountView.dataPtr ma+101) e.sequence

structure Inputs (s : SvmState) (ma src dst kind : Ptr) (e : Movement) : Prop where
  layout : Layout s
  schema : e.schema = 7
  mode : e.kind = kind.toUInt8
  slot : e.slot = s.slot
  domain : Address.Stored s (AccountView.dataPtr ma+10) e.domain
  name : Address.Stored s (AccountView.dataPtr ma+42) e.owner
  fromKey : Address.Stored s (AccountView.keyPtr src) e.source
  toKey : Address.Stored s (AccountView.keyPtr dst) e.destination
  sequence : Field s (AccountView.dataPtr ma+101) e.sequence
  left : Field s (cashAt ma src kind) e.sourceAfter
  right : Field s (cashAt ma dst kind) e.destinationAfter

def beginEvent (ma buf : Ptr) : SolanaM Unit := do
  let e := buf+16
  let m := AccountView.dataPtr ma
  storeU64 buf 0 e
  storeU64 buf 8 178
  storeU64 e 0 0x7416e16beb64a174
  storeU8 e 8 7
  memcpy (e + 9) (m + 10) 32
  storeU64 e 41 (← getClockSlot)

def identities (buf ma src dst kind : Ptr) : SolanaM Unit := do
  let e := buf+16
  let m := AccountView.dataPtr ma
  storeU64 e 49 (← loadU64 m 101)
  storeU8 e 57 kind.toUInt8
  memcpy (e + 58) (m + 42) 32
  memcpy (e + 90) (AccountView.keyPtr src) 32
  memcpy (e + 122) (AccountView.keyPtr dst) 32

def amounts (buf ma src dst n kind : Ptr) : SolanaM Unit := do
  let e := buf+16
  storeU64 e 154 n
  let a := if ma == src || kind == 3 then 83 else 45
  let b := if ma == dst || kind == 3 then 83 else 45
  storeU64 e 162 (← loadU64 (AccountView.dataPtr src) a)
  storeU64 e 170 (← loadU64 (AccountView.dataPtr dst) b)
  sysLogData buf 1

theorem parts (ma src dst n kind : Ptr) :
    Owner.emit ma src dst n kind = (do
      let buf ← stackAlloc 200
      beginEvent ma buf
      identities buf ma src dst kind
      amounts buf ma src dst n kind : SolanaM Unit) := by
  simp only [beginEvent,identities,GovernRole.assoc]
  rfl

def prefixBytes (p : Ptr) (e : Movement) :=
  description p ++ [116,161,100,235,107,225,22,116,e.schema] ++
    encode 32 e.domain.toNat ++ encode 8 e.slot.toNat

def parties (p : Ptr) (e : Movement) :=
  prefixBytes p e ++ encode 8 e.sequence.toNat ++ [e.kind] ++ encode 32 e.owner.toNat ++
    encode 32 e.source.toNat ++ encode 32 e.destination.toNat

theorem prefixSize (p : Ptr) (e : Movement) : (prefixBytes p e).length = 65 := by
  simp [prefixBytes,description,width]

theorem partiesSize (p : Ptr) (e : Movement) : (parties p e).length = 170 := by
  simp [parties,prefixSize,width]

theorem beginStep {s : SvmState} {ma src dst kind : Ptr} {e : Movement}
    (input : Header s ma src dst kind e) :
    ∃ p t, stackAlloc 200 s = .ok p {s with stackSp := p} ∧
      beginEvent ma p {s with stackSp := p} = .ok () t ∧ Built s t p (prefixBytes p e) := by
  let p := s.stackSp-200
  let q := p+16
  have room := input.layout.room
  have lev : p.toNat + 200 = s.stackSp.toNat := by
    unfold p
    rw [u64_sub_toNat_noWrap (by change 200 ≤ _;omega),show (200:Ptr).toNat = 200 by rfl]
    omega
  have b0 := start s p (by omega)
  have b1 := wide b0 p q (by simp) (by decide)
  have b2 := wide b1 (p+8) 178 (by simp [width]) (by simp [width])
  have b3 := wide b2 q 0x7416e16beb64a174 (by simp [width,q]) (by simp [width])
  have b4 := single b3 (q+8) 7 (by simp [width,q,UInt64.add_assoc]) (by simp [width])
  obtain ⟨cp,b5⟩ := copy b4 input.domain (q+9) (by simp [width,q,UInt64.add_assoc])
    (by simp [width])
  obtain ⟨clk,b6⟩ := clock input.layout b5 lev (by simp [width])
  have b7 := wide b6 (q+41) s.slot (by simp [width,q,UInt64.add_assoc];rfl) (by simp [width])
  let h := ((({s with stackSp := p}.writeU64 p q).writeU64 (p+8) 178).writeU64 q
    0x7416e16beb64a174).writeU8 (q+8) 7
  let k := OwnerBytes.afterCopy h (q+9) (AccountView.dataPtr ma+10) 32
  let post := (OwnerClock.stamp k).writeU64 (q+41) s.slot
  refine ⟨p,post,rfl,?_,?_⟩
  · change memcpy (q+9) (AccountView.dataPtr ma+10) 32 h = .ok () k at cp
    change getClockSlot k = .ok s.slot (OwnerClock.stamp k) at clk
    simp only [beginEvent,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,storeU8,rawStoreU8,
      UInt64.add_zero]
    rw [show q = p+16 by rfl] at cp
    unfold h q at cp
    rw [cp]
    simp only [clk]
    rfl
  · rw [prefixBytes,input.schema,input.slot]
    simp only [description,List.nil_append,List.append_assoc] at b7 ⊢
    exact b7

theorem fromField {s t : SvmState} {p a v : Ptr} {xs : Bytes}
    (b : Built s t p xs) (f : Field s a v) : t.readU64 a = v :=
  (original b _ f.above f.fits).trans f.value

theorem identityStep {s t : SvmState} {p ma src dst kind : Ptr} {e : Movement}
    (input : Header s ma src dst kind e) (b : Built s t p (prefixBytes p e)) :
    ∃ u, identities p ma src dst kind t = .ok () u ∧ Built s u p (parties p e) := by
  let q := p+16
  have b1 := wide b (q+49) e.sequence (by simp [prefixSize,q,UInt64.add_assoc])
    (by simp [prefixSize])
  have b2 := single b1 (q+57) kind.toUInt8 (by simp [prefixSize,width,q,UInt64.add_assoc])
    (by simp [prefixSize,width])
  obtain ⟨owner,b3⟩ := copy b2 input.name (q+58) (by simp [prefixSize,width,q,UInt64.add_assoc])
    (by simp [prefixSize,width])
  obtain ⟨first,b4⟩ := copy b3 input.fromKey (q+90) (by simp [prefixSize,width,q,UInt64.add_assoc])
    (by simp [prefixSize,width])
  obtain ⟨last,b5⟩ := copy b4 input.toKey (q+122) (by simp [prefixSize,width,q,UInt64.add_assoc])
    (by simp [prefixSize,width])
  refine ⟨_,?_,by unfold parties; rw [input.mode]; exact b5⟩
  · unfold q at owner first last
    simp only [identities,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,storeU64,rawStoreU64,
      storeU8,rawStoreU8,fromField b input.sequence,owner,first,last]
    rfl

theorem loggedTrace {s t : SvmState} (e : Bytes) (silent : traceOf t = traceOf s) :
    traceOf (OwnerTriple.logged t [e]) = traceOf (OwnerTriple.logged s [e]) := by
  simp only [traceOf,Prod.mk.injEq] at silent
  simp only [OwnerTriple.logged,traceOf,Prod.mk.injEq]
  grind

structure Emits (s post : SvmState) (e : Movement) : Prop where
  trace : traceOf post = traceOf (OwnerTriple.logged s [movement e])
  keep : ∀ x : Ptr, s.stackSp.toNat ≤ x.toNat → post.mem x = s.mem x

theorem amountStep {s t : SvmState} {p ma src dst kind : Ptr} {e : Movement}
    (input : Inputs s ma src dst kind e) (b : Built s t p (parties p e)) :
    ∃ post, amounts p ma src dst e.amount kind t = .ok () post ∧ Emits s post e := by
  let q := p+16
  have b1 := wide b (q+154) e.amount (by simp [partiesSize,q,UInt64.add_assoc])
    (by simp [partiesSize])
  have b2 := wide b1 (q+162) e.sourceAfter (by simp [partiesSize,width,q,UInt64.add_assoc])
    (by simp [partiesSize,width])
  have b3 := wide b2 (q+170) e.destinationAfter (by simp [partiesSize,width,q,UInt64.add_assoc])
    (by simp [partiesSize,width])
  let u := ((t.writeU64 (q+154) e.amount).writeU64 (q+162) e.sourceAfter).writeU64
    (q+170) e.destinationAfter
  have built : Built s u p (description p ++ movement e) := by
    simp only [parties,prefixBytes,movement,List.append_assoc] at b3 ⊢
    exact b3
  have done := finish built (by simp [movement,width])
  have debit := fromField b1 input.left
  have dest := fromField b2 input.right
  unfold cashAt at debit dest
  unfold q at debit dest
  refine ⟨OwnerTriple.logged u [movement e],?_,⟨loggedTrace _ built.trace,built.keeps⟩⟩
  simp only [amounts,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,storeU64,rawStoreU64,debit,dest]
  exact done

theorem emitted {s : SvmState} {ma src dst kind : Ptr} {e : Movement}
    (input : Inputs s ma src dst kind e) :
    ∃ post, Owner.emit ma src dst e.amount kind s = .ok () post ∧ Emits s post e := by
  have header : Header s ma src dst kind e :=
    ⟨input.layout,input.schema,input.mode,input.slot,input.domain,input.name,input.fromKey,
      input.toKey,input.sequence⟩
  obtain ⟨p,t,alloc,beg,b⟩ := beginStep header
  obtain ⟨u,keys,k⟩ := identityStep header b
  obtain ⟨v,done,h⟩ := amountStep input k
  refine ⟨v,?_,h⟩
  simp only [parts,Bind.bind,SolanaM.bind,alloc,beg,keys,done]

end Program.OwnerEmit
