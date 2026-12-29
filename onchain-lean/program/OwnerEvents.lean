import OwnerErrors

/-! The canonical attachment path is silent, including any effects
before a late error. Inspect the returned state before bank rollback. -/
namespace Program.OwnerEvents
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire
open OwnerEntry OwnerAdmission OwnerScratch OwnerScan OwnerErrors

def traceOf (s : SvmState) :=
  (s.unixTimestamp, s.slot, s.logs, s.cpiTrace, s.cpiCalls, s.returnData, s.returnDataProgramId, s.txDataAllocated)

def observed {α : Type} (step : SvmStep α) :=
  match step with
  | .ok _ t => traceOf t
  | .err _ t => traceOf t

theorem bytes (s : SvmState) (p : Ptr) (xs : Bytes) :
    traceOf (s.writeBytes p xs) = traceOf s := by
  induction xs generalizing s p with
  | nil => rfl
  | cons b xs ih =>
    rw [SvmState.writeBytes,ih]
    rfl

theorem checkedAddress {s t : SvmState} {buf n id off key : Ptr}
    (ok : checkKey buf n id off key s = .ok () t) : traceOf t = traceOf s := by
  rw [checkKey,bind_ok_iff] at ok
  obtain ⟨code,w,created,rest⟩ := ok
  simp only [bind_ok_iff,OwnerContext.one,Owner.check,require_ok_iff,
    beq_iff_eq,requireKeyEq_ok_iff] at rest
  obtain ⟨v,⟨rfl,rfl⟩,_,rfl⟩ := rest
  obtain ⟨data,_,rfl⟩ := addressResult _ _ _ _ _ _ created
  exact bytes ..

theorem pairTrace (s : SvmState) (buf off v n : Ptr) :
    traceOf (pair s buf off v n) = traceOf s := rfl

theorem wordTrace (s : SvmState) (p v : Ptr) :
    traceOf (s.writeU64 p v) = traceOf s := rfl

theorem shortTrace (s : SvmState) (p : Ptr) (v : UInt32) :
    traceOf (s.writeU32 p v) = traceOf s := rfl

theorem prepared {s t u : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    (base : Canonical s t u p xs) : traceOf t = traceOf s ∧ traceOf u = traceOf t := by
  have m : checkKey (s.stackSp-104) 4 (pid s p xs) 72 (AccountView.keyPtr (acc p xs))
      (marginArgs s (signer p xs) (acc p xs)) = .ok () t := base.marginKey
  have a : checkKey (t.stackSp-88) 3 (pid s p xs) 56 (AccountView.keyPtr (marketAcc p xs))
      (marketArgs t (marketAcc p xs)) = .ok () u := base.marketKey
  constructor
  · rw [checkedAddress m]
    simp only [marginArgs,pairTrace,wordTrace]
    rfl
  · rw [checkedAddress a]
    simp only [marketArgs,pairTrace,wordTrace]
    rfl

theorem shifts (s : SvmState) (base n target pos : Ptr)
    (space : Fits base) (k : Nat) (small : k ≤ 15) :
    observed (scan base n target k pos s) = traceOf s := by
  induction k generalizing s pos with
  | zero => rfl
  | succ k ih =>
    have roomAt := room base space k small
    rw [scan]
    simp only [Bind.bind,SolanaM.bind,OwnerBytes.shiftStep s base n target pos
      (UInt64.ofNat k) (fun _ => roomAt)]
    by_cases skip : n ≤ UInt64.ofNat k
    · simp only [skip,ite_true]
      exact ih _ _ (by omega)
    simp only [skip,ite_false]
    by_cases equal : (s.readU32 (loc base k)).toUInt64 = target
    · rw [ite_eq_left equal]; rfl
    rw [ite_eq_right equal]
    by_cases lt : (s.readU32 (loc base k)).toUInt64 < target
    · rw [ite_eq_left lt]; exact ih _ _ (by omega)
    rw [ite_eq_right lt]
    exact ih (OwnerBytes.afterCopy s (loc base k + 96) (loc base k) 96) (UInt64.ofNat k) (by omega)

theorem fields (s : SvmState) (p : Ptr) (n : Nat) :
    traceOf (OwnerFresh.fields s p n) = traceOf s := by
  induction n with
  | zero => rfl
  | succ n ih => exact ih

theorem finalWrites (s : SvmState) (m b n target pos : Ptr) :
    observed (finish m b n target pos s) = traceOf s := by
  rw [OwnerFresh.finishStep,OwnerProof.bumpStep]
  split <;> simp only [observed,wordTrace,OwnerFresh.metadata,shortTrace,OwnerFresh.fresh,fields]

theorem scanFinish (s : SvmState) (m base n target : Ptr) (space : Fits base) :
    observed ((do let pos ← scan base n target 15 n
                  finish m base n target pos : SolanaM Unit) s) = traceOf s := by
  have before := shifts s base n target n space 15 (by decide)
  simp only [Bind.bind,SolanaM.bind]
  cases step : scan base n target 15 n s with
  | ok pos t =>
    rw [step] at before
    exact (finalWrites t m base n target pos).trans before
  | err e t =>
    rw [step] at before
    exact before

theorem attachment (t u : SvmState) (m a id : Ptr) (fits : m.toNat+1698 ≤ 2^64)
    (ok : OwnerIndex.context m a id t = .ok () u) :
    observed (Owner.attach m a id t) = traceOf u := by
  have base : Fits (m+154) := by
    unfold Fits
    have off : (m+154).toNat = m.toNat + 154 := u64_add_ofNat_toNat_noWrap (k := 154) (by omega)
    omega
  rw [OwnerIndex.checked t u m a id ok]
  split
  · split
    · split
      · exact scanFinish u m _ _ _ base
      · rfl
    · rfl
  · rfl

theorem silent {s t u : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m a : Raw} (link : Linked s p xs r o m a)
    (base : Canonical s t u p xs) :
    observed (Owner.entry p s) = traceOf s := by
  obtain ⟨mt,ut⟩ := prepared base
  have wire := OwnerImage.read64 link.ix 0 (by decide)
  have ixTag : s.readU64 (afterAccsPtr p xs + 8) = OwnerEntry.tag := by
    rw [← UInt64.toNat_inj]
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at wire
    exact wire.trans (by decide)
  rw [entryStep link.serialized link.sizeIx link.count ixTag link.first base.signed]
  dsimp only
  by_cases live : Live t (parent p xs)
  · have ma := (marginCheck s t (signer p xs) (acc p xs) (pid s p xs) 6006).mpr
      ⟨base.header,base.marginKey,live⟩
    rw [ma]
    change observed (Owner.attach (parent p xs) (marketAcc p xs) (pid s p xs) t) = traceOf s
    by_cases enabled : OwnerContext.Eligible t u (parent p xs) (AccountView.dataPtr (marketAcc p xs))
    · have ok := (OwnerContext.contextCheck t u (parent p xs) (marketAcc p xs) (pid s p xs)).mpr
        ⟨base.marketHeader,base.marketKey,enabled⟩
      have fits := link.margin.fits
      rw [link.size] at fits
      exact (attachment _ _ _ _ _ fits ok).trans (ut.trans mt)
    rw [unlisted base.marketHeader base.marketKey enabled]
    split
    · exact ut.trans mt
    exact mt
  rw [inactive base.header base.marginKey base.bound live]
  exact mt

end Program.OwnerEvents
