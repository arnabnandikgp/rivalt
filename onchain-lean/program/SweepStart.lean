import SweepInduction

namespace Program.SweepStart
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry
open CollectFunding CollectPoolLocator WithdrawBuffers
variable {s t u base : SvmState} {ctx a r l cur : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs rows : List Row} {f : Custody.State} {d : Layout} {p : Slots} {b : Book}
    {entries : List Raw} {used : List Key}

open SweepWindow CollectAllocate CollectDebit WideMemory CollectTable

variable {count amount : Ptr} {v : Int} {cs : List Collection}

/- Before a payment only the preparation mask, sums and prepared
cells may have changed. In particular the paid prefix is still zero. -/
theorem first (occ : Occupied s p b count) (pre : Before s t u p b amount rows v cs) :
    Initial b t (positions b) ∧ b.ctx.toNat+1440 = s.stackSp.toNat ∧
    Pointers u b.ctx p ∧ Paid u b.ctx 0 ∧
    u.readU64 (b.ctx+152) = t.readU64 (b.ctx+152) ∧ CollectSearch.Stable s u := by
  obtain ⟨boot,_,_,mem⟩ := pre
  have top := occ.inputs.low
  have room := occ.inputs.space
  have level := boot.frame.level
  have cap : positions b ≤ 16 := occ.inputs.cap
  have ctx : b.ctx.toNat+1440 = s.stackSp.toNat := by
    rw [occ.inputs.ctx];exact CollectAllocate.position (by omega)
  have kept (j : Ptr) (lo : b.ctx.toNat ≤ j.toNat)
      (area : j.toNat < b.ctx.toNat+24 ∨
        (b.ctx.toNat+128 ≤ j.toNat ∧ j.toNat < b.ctx.toNat+160) ∨ 0x400000000 ≤ j.toNat) :
      u.mem j = t.mem j := by
    refine mem.keep _ (by omega) ⟨by omega,by omega,?_⟩
    intro k lt
    have off : (cell b k).toNat = b.ctx.toNat+(160+80*k) := u64_add_ofNat_toNat_noWrap (by omega)
    unfold inSpanNat
    omega
  have word (a : Ptr) (lo : b.ctx.toNat ≤ a.toNat)
      (area : a.toNat+8 ≤ b.ctx.toNat+24 ∨
        (b.ctx.toNat+128 ≤ a.toNat ∧ a.toNat+8 ≤ b.ctx.toNat+160)) :
      u.readU64 a = t.readU64 a :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => kept j (by omega) (by omega))
  have off (n : Nat) (small : n ≤ 152) : (b.ctx+UInt64.ofNat n).toNat = b.ctx.toNat+n :=
    u64_add_ofNat_toNat_noWrap (by omega)
  have d : (b.ctx+8).toNat = b.ctx.toNat+8 := off 8 (by decide)
  have m : (b.ctx+16).toNat = b.ctx.toNat+16 := off 16 (by decide)
  have ticks : (b.ctx+128).toNat = b.ctx.toNat+128 := off 128 (by decide)
  have last : (b.ctx+144).toNat = b.ctx.toNat+144 := off 144 (by decide)
  have endAt : (b.ctx+152).toNat = b.ctx.toNat+152 := off 152 (by decide)
  have amt : value u (b.ctx+128) = value t (b.ctx+128) :=
    WideMemory.unchanged (by unfold Fits;omega) (fun j ge lt => kept j (by omega) (by omega))
  have init : Initial b t (positions b) :=
    ⟨boot.site,boot.empty.sums,cap,by unfold positions;omega,by omega,occ.maps _ boot⟩
  refine ⟨init,ctx,⟨(word _ (by omega) (by omega)).trans boot.pointers.program,
    (word _ (by omega) (by omega)).trans boot.pointers.domain,
    (word _ (by omega) (by omega)).trans boot.pointers.margin⟩,
    ⟨amt.trans boot.empty.prefixPaid,?_⟩,word _ (by omega) (by omega),?_⟩
  · rw [word _ (by omega) (by omega),boot.empty.charged];rfl
  · intro j ge
    exact (kept j (by omega) (by omega)).trans (boot.frame.keep j (by omega))

end Program.SweepStart
