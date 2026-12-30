import OwnerEmit

namespace Program.OwnerPay
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashEntry CashAccounts OwnerImage OwnerDual OwnerEvents OwnerEmit

/-! Relate event fields to the two output images. Key addresses refer
to the input headers, and both balances are read after all stores. -/

theorem keyAt {s : SvmState} {p : Ptr} {a : Raw} (im : BytesAt s p a.data)
    (above : s.stackSp.toNat ≤ p.toNat) (n : Nat) (room : n+32 ≤ a.data.length) :
    Address.Stored s (p+UInt64.ofNat n) (key a n) := by
  have := im.fits
  have off : (p+UInt64.ofNat n).toNat = p.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
  exact ⟨by omega,⟨by rw [width];omega,AccountImage.asKey im n room⟩⟩

theorem fieldAt {s : SvmState} {p : Ptr} {a : Raw} (im : BytesAt s p a.data)
    (above : s.stackSp.toNat ≤ p.toNat) (n : Nat) (room : n+8 ≤ a.data.length) :
    Field s (p+UInt64.ofNat n) (word a n) := by
  have := im.fits
  have off : (p+UInt64.ofNat n).toNat = p.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
  exact ⟨by omega,by omega,OwnerRead.wordAt im n room⟩

structure Headers (s : SvmState) (ma ip : Ptr) (a c : Raw) (slot : UInt64) (used : Nat) : Prop where
  room : 240 + used < s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  align : s.stackSp.toNat % 8 = 0
  clock : slot = s.slot
  first : Address.Stored s (AccountView.keyPtr ma) a.account.key
  second : Address.Stored s (AccountView.keyPtr ip) c.account.key
  firstEnd : (AccountView.keyPtr ma).toNat + 32 ≤ (AccountView.dataPtr ma).toNat
  middle : (AccountView.dataPtr ma).toNat + 1698 ≤ (AccountView.keyPtr ip).toNat
  secondEnd : (AccountView.keyPtr ip).toNat + 32 ≤ (AccountView.dataPtr ip).toNat

structure Prepared (s t : SvmState) (ma ip : Ptr) (a c : Raw) (slot : UInt64) : Prop where
  layout : EventBuffer.Layout t
  clock : slot = t.slot
  trace : traceOf t = traceOf s
  le : t.stackSp.toNat ≤ s.stackSp.toNat
  first : Address.Stored t (AccountView.keyPtr ma) a.account.key
  second : Address.Stored t (AccountView.keyPtr ip) c.account.key
  m : t.stackSp.toNat ≤ (AccountView.dataPtr ma).toNat
  p : t.stackSp.toNat ≤ (AccountView.dataPtr ip).toNat
  distinct : ma ≠ ip

theorem prepared {s t u : SvmState} {ma ip slot : Ptr} {a c x y : Raw} {used : Nat}
    (hdr : Headers s ma ip a c slot used) (multiple : used % 8 = 0)
    (top : u.stackSp.toNat + used = s.stackSp.toNat)
    (keep : ∀ z : Ptr, s.stackSp.toNat ≤ z.toNat → t.mem z = s.mem z)
    (trace : traceOf t = traceOf s)
    (both : Both t u (AccountView.dataPtr ma) (AccountView.dataPtr ip) x.data y.data)
    (ms : x.data.length = 1698) : Prepared s u ma ip a c slot := by
  obtain ⟨room,below,align,slotEq,first,second,fe,mid,se⟩ := hdr
  have hi := first.above
  have le : u.stackSp.toNat ≤ s.stackSp.toNat := by omega
  have same := both.quiet.trans trace
  have preserve (z : Ptr) (above : s.stackSp.toNat ≤ z.toNat)
      (l : ¬inSpanNat (AccountView.dataPtr ma) x.data.length z)
      (r : ¬inSpanNat (AccountView.dataPtr ip) y.data.length z) : u.mem z = s.mem z :=
    (both.frame z l r).trans (keep z above)
  have outside (p : Ptr) (k : Key) (h : Address.Stored s p k)
      (order : p.toNat + 32 ≤ (AccountView.dataPtr ma).toNat ∨
        (AccountView.dataPtr ma).toNat+1698 ≤ p.toNat ∧ p.toNat+32 ≤ (AccountView.dataPtr ip).toNat) :
      Address.Stored u p k := by
    have z := h.above
    have fit := h.bytes.fits
    refine ⟨by omega,⟨fit,?_⟩⟩
    intro j hj
    have pos : (p+UInt64.ofNat j).toNat = p.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
    have lt : j < 32 := by simpa only [width] using hj
    rw [preserve _ (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega),h.bytes.data]
  refine ⟨⟨by omega,by omega,by omega⟩,slotEq.trans (congrArg (fun q => q.2.1) same).symm,
    same,le,outside _ _ first (.inl fe),outside _ _ second (.inr ⟨mid,se⟩),
    by omega,by omega,?_⟩
  · intro eq
    subst ip
    omega

def event (o a c : Raw) (slot kind n seq l r : UInt64) (forward : Bool) : Movement :=
  ⟨7,key a 10,slot,seq,kind.toUInt8,o.account.key,
    if forward then a.account.key else c.account.key,
    if forward then c.account.key else a.account.key,n,l,r⟩

def send (ma ip kind n : Ptr) (forward : Bool) : SolanaM Unit :=
  Owner.emit ma (if forward then ma else ip) (if forward then ip else ma) n kind

structure Values (o a x y : Raw) (kind seq l r : UInt64) (forward : Bool) : Prop where
  size : x.data.length = 1698
  other : (if kind == 3 then 83 else 45) + 8 ≤ y.data.length
  domain : key x 10 = key a 10
  owner : key x 42 = o.account.key
  sequence : word x 101 = seq
  first : word x 83 = if forward then l else r
  second : word y (if kind == 3 then 83 else 45) = if forward then r else l

theorem inputs {s t : SvmState} {ma ip slot kind seq l r : Ptr} {o a c x y : Raw} {forward : Bool}
    (prep : Prepared s t ma ip a c slot)
    (m : BytesAt t (AccountView.dataPtr ma) x.data) (p : BytesAt t (AccountView.dataPtr ip) y.data)
    (vals : Values o a x y kind seq l r forward) (n : Ptr) :
    Inputs t ma (if forward then ma else ip) (if forward then ip else ma) kind
      (event o a c slot kind n seq l r forward) := by
  have ms := vals.size
  have domain := keyAt m prep.m 10 (by omega)
  have name := keyAt m prep.m 42 (by omega)
  have revision := fieldAt m prep.m 101 (by omega)
  have left := fieldAt m prep.m 83 (by omega)
  have right := fieldAt p prep.p _ vals.other
  rw [vals.domain] at domain
  rw [vals.owner] at name
  rw [vals.sequence] at revision
  rw [vals.first] at left
  rw [vals.second] at right
  have ptr : cashAt ma ip kind =
      AccountView.dataPtr ip + UInt64.ofNat (if kind == 3 then 83 else 45) := by
    simp [cashAt,prep.distinct]
    split <;> rfl
  cases forward
  · exact ⟨prep.layout,rfl,rfl,prep.clock,domain,name,prep.second,prep.first,revision,
      by change Field t (cashAt ma ip kind) l; rw [ptr]; exact right,
      by simpa [cashAt,event] using left⟩
  · exact ⟨prep.layout,rfl,rfl,prep.clock,domain,name,prep.first,prep.second,revision,
      by simpa [cashAt,event] using left,
      by change Field t (cashAt ma ip kind) r; rw [ptr]; exact right⟩

theorem paid {s t u : SvmState} {ma ip slot kind seq l r : Ptr}
    {o a c x y : Raw} {forward : Bool} {used : Nat}
    (hdr : Headers s ma ip a c slot used) (multiple : used % 8 = 0)
    (top : u.stackSp.toNat + used = s.stackSp.toNat)
    (keep : ∀ z : Ptr, s.stackSp.toNat ≤ z.toNat → t.mem z = s.mem z)
    (trace : traceOf t = traceOf s)
    (both : Both t u (AccountView.dataPtr ma) (AccountView.dataPtr ip) x.data y.data)
    (vals : Values o a x y kind seq l r forward) (n : Ptr) :
    ∃ post, send ma ip kind n forward u = .ok () post ∧
      OwnerTriple.Effects s post (AccountView.dataPtr ma) (AccountView.dataPtr ip) x y
        [movement (event o a c slot kind n seq l r forward)] := by
  have prep := prepared hdr multiple top keep trace both vals.size
  obtain ⟨post,step,result⟩ := emitted (inputs prep both.left both.right vals n)
  have image {p : Ptr} {data : Bytes} (im : BytesAt u p data) (above : u.stackSp.toNat ≤ p.toNat) :
      BytesAt post p data := by
    have := im.fits
    refine ⟨im.fits,?_⟩
    intro j hj
    have pos : (p+UInt64.ofNat j).toNat = p.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
    rw [result.keep _ (by omega),im.data]
  refine ⟨post,step,image both.left prep.m,image both.right prep.p,?_,
    result.trace.trans (loggedTrace _ prep.trace)⟩
  intro z above l r
  exact (result.keep _ (Nat.le_trans prep.le above)).trans
    ((both.frame _ l r).trans (keep z above))

end Program.OwnerPay
