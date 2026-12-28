import BankFrame

namespace Program.BankPreserve
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
variable {s t : SvmState} {p q len : Ptr} {a d : SerializedAccSpec} {xs : List SerializedAccSpec}
    {i j : Nat} {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankWire BankPair BankFrame

theorem words (fixed : same s t q i) (fit : q.toNat+i ≤ 2^64) :
    bytes t q i = bytes s q i := by
  unfold bytes
  apply congrArg (List.ofFn (n := i))
  funext k
  have pos : (q+UInt64.ofNat k.val).toNat = q.toNat+k.val :=
    u64_add_ofNat_toNat_noWrap (by omega)
  exact fixed _ (by omega) (by omega)

structure Preserved (s t : SvmState) (p : Ptr) (a d : SerializedAccSpec) (len : Ptr) : Prop where
  serialized : ValidSerializedInput t p [a,d] len
  owner : first t p a d = first s p a d
  instruction : message t p [a,d] len = message s p [a,d] len
  program : program t p [a,d] len = program s p [a,d] len

theorem pair (h : Invocation s p a d len r)
    (eff : OwnerOutput.Effects s t (OwnerEntry.parent p [a,d]) m) :
    Preserved s t p a d len := by
  let x := accPtr p [a,d] 0
  let y := accPtr p [a,d] 1
  let z := afterAccsPtr p [a,d]
  let ma := OwnerEntry.parent p [a,d]
  obtain ⟨one,loA,hiA,_,_⟩ := BankLayout.slot h.wire (i := 0) rfl h.owner
  obtain ⟨two,loB,hiB,_,_⟩ := BankLayout.slot h.wire (i := 1) rfl h.margin
  change x.toNat+88+a.dataLen.toNat ≤ y.toNat at hiA
  change y.toNat+88+d.dataLen.toNat ≤ z.toNat at hiB
  rw [h.size] at hiB
  have addr : x.toNat = p.toNat+8 := by
    rw [show x = accPtr p [a,d] 0 by rfl,h.wire.accPtr_toNat (Nat.zero_le _)]
    rfl
  have lo := h.wire.aboveAccLo
  have below := h.aligned.below
  have high : z.toNat+8+len.toNat+32 < 2^64 := by
    rw [show z = accPtr p [a,d] [a,d].length by rfl,h.wire.accPtr_toNat (Nat.le_refl _)]
    exact h.wire.noWrap
  have owner : (AccountView.dataPtr x).toNat = x.toNat+88 := u64_add_ofNat_toNat_noWrap (k := 88) (by omega)
  have parent : ma.toNat = y.toNat+88 := u64_add_ofNat_toNat_noWrap (k := 88) (by omega)
  have msg : (OwnerPair.message p [a,d]).toNat = z.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by change z.toNat + 8 < _;omega)
  have pid : (OwnerPair.program p [a,d] len).toNat = z.toNat+8+len.toNat := by
    rw [OwnerPair.program,u64_add_toNat_noWrap (by omega),msg]
  have before (q : Ptr) (n : Nat) (lower : p.toNat ≤ q.toNat) (upper : q.toNat+n ≤ y.toNat+88) :
      same s t q n := by
    intro j ge lt
    apply eff.2 j (by omega)
    change ¬ inSpanNat ma 1698 j
    unfold inSpanNat
    omega
  have after (q : Ptr) (n : Nat) (lower : z.toNat ≤ q.toNat) : same s t q n := by
    intro j ge lt
    apply eff.2 j (by omega)
    change ¬ inSpanNat ma 1698 j
    unfold inSpanNat
    omega
  refine ⟨⟨lo,h.wire.noWrap,h.wire.lenLt64,?_,?_,?_⟩,?_,?_,?_⟩
  · exact (MemBytes.readU64_of_mem_eq (by omega) (before p 8 (by omega) (by omega))).trans h.wire.numAccsEq
  · intro k hk
    change k < 2 at hk
    match k with
    | 0 => exact header one h.owner (before x 88 (by omega) (by omega)) (by change x.toNat+88 ≤ _;omega)
    | 1 => exact header two h.margin (before y 88 (by omega) (by omega)) (by change y.toNat+88 ≤ _;omega)
    | k+2 => omega
  · exact (MemBytes.readU64_of_mem_eq (by change z.toNat+8 ≤ _;omega) (after z 8 (by omega))).trans h.wire.ixLenEq
  · have eq := words (before (AccountView.dataPtr x) a.dataLen.toNat (by omega) (by omega)) (by omega)
    exact congrArg (fun data => {first s p a d with data}) eq
  · exact words (after _ len.toNat (by rw [msg];omega)) (by omega)
  · have eq := pubkey (after (OwnerPair.program p [a,d] len) 32 (by omega)) (by omega) 0 (by decide)
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at eq
    exact congrArg identity eq

end Program.BankPreserve
