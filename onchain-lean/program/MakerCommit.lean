import MakerStore

namespace Program.MakerCommit
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}

def finish (book p epoch prev anchor slot time : Ptr) : SolanaM Unit := do
  storeU64 p 42 epoch
  storeU64 p 50 (prev+1)
  storeU64 p 58 anchor
  storeU64 p 66 slot
  storeU64 p 74 time
  MakerPublish.emit book p

structure Input (s : SvmState) (book p : Ptr) (b a : Raw) : Prop where
  name : BytesAt s (AccountView.keyPtr book) (Governance.asBytes b.account.key)
  data : BytesAt s p a.data
  size : 82 ≤ a.data.length
  room : 104 ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ (AccountView.keyPtr book).toNat
  order : (AccountView.keyPtr book).toNat+32 ≤ p.toNat

structure Result (s t : SvmState) (p : Ptr) (e : MakerRule.Env) (q : Terms) (b a : Raw) : Prop where
  image : BytesAt t p (revised e q a).data
  eventLog : traceOf t = traceOf (OwnerTriple.logged s [event e q b])
  frame : ∀ j, s.stackSp.toNat ≤ j.toNat → ¬ inSpanNat p a.data.length j → t.mem j = s.mem j

theorem committed (h : Input s book p b a)
    (eq : MakerStore.bytes epoch (prev+1) anchor slot time = body e q) :
    ∃ t, finish book p epoch prev anchor slot time s = .ok () t ∧ Result s t p e q b a := by
  let w := MakerStore.write s p epoch (prev+1) anchor slot time
  have step := MakerStore.stored h.data h.size epoch (prev+1) anchor slot time
  rw [eq] at step
  have lvl : w.stackSp = s.stackSp := rfl
  have width := (MakerRule.stored e q a h.size).1
  have key := OwnerDual.carry h.name step (by
    intro j k ne
    have gap := h.order
    rw [Governance.asBytes,Wire.width] at k
    unfold inSpanNat at *
    omega)
  have enough := h.size
  have room := h.data.fits
  have low := h.above
  have before := h.order
  have pos : (p+42).toNat = p.toNat+42 := u64_add_ofNat_toNat_noWrap (k := 42) (by omega)
  have data := MakerStore.payload step.data enough (lengths e q b).1
  have input : MakerEmit.Input w book p e q b :=
    ⟨by rw [lvl];exact h.room,key,data,by rw [lvl];exact low,by rw [lvl];omega⟩
  obtain ⟨t,op,trace,keep⟩ := MakerEmit.emitted input
  have im : BytesAt w p (revised e q a).data := step.data
  refine ⟨t,?_,⟨im.fits,?_⟩,trace.trans (OwnerEmit.loggedTrace _ step.quiet),?_⟩
  · simp only [finish,Bind.bind,SolanaM.bind,storeU64,rawStoreU64]
    exact op
  · intro i hi
    have len := im.fits
    rw [keep _ (by rw [lvl,u64_add_ofNat_toNat_noWrap (by omega)];omega),im.data]
  · intro j jlo no
    rw [keep _ (by rw [lvl];exact jlo)]
    exact step.frame j (by change ¬ inSpanNat p (revised e q a).data.length j;rw [width];exact no)

end Program.MakerCommit
