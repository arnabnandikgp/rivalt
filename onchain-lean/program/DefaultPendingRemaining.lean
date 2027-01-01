import DefaultPendingSpace

namespace Program.DefaultPendingRemaining
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultPendingSpace (Layout kept)
open AdlPermitWitnessed (Ready Exact)
open AdlPermitPageData (Page)
open BankSetupMap (Call)
open BankTable (descriptor member)
open StartInput (Input)
variable {r : Row}

theorem lifted (im : Slot s q.first r.raw r.funds) (lay : Layout q b)
    (base : q.first.toNat+88 < 2^64)
    (stage : DefaultPendingAllocation.Staged s t q rt b) :
    Page t q.pid q.first rt r.raw := by
  have hi := im.info.above
  have far := lay.page
  have post := stage.2.stack
  have key : (keyPtr q.first).toNat = q.first.toNat+8 := u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have own : (ownerPtr q.first).toNat = q.first.toNat+40 := u64_add_ofNat_toNat_noWrap (k:=40) (by omega)
  have len : (q.first+ABI.accDataLenOffset).toNat = q.first.toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have data : (dataPtr q.first).toNat = q.first.toNat+88 := u64_add_ofNat_toNat_noWrap (k:=88) (by omega)
  have flag : (q.first+ABI.accIsExecutableOffset).toNat = q.first.toNat+3 :=
    u64_add_ofNat_toNat_noWrap (k:=3) (by omega)
  have move {j : Ptr} {bs : Bytes} (above : q.first.toNat ≤ j.toNat) (src : BytesAt s j bs) :
      BytesAt t j bs := FundEvent.move src (fun _ _ _ => kept lay stage.2 _ (by omega) (by omega))
  have cap := im.data.fits
  refine ⟨⟨⟨by omega,(kept lay stage.2 q.first hi (by omega)).trans im.info.marker,
    ⟨by omega,move (by omega) im.info.address.bytes⟩,⟨by omega,move (by omega) im.info.program.bytes⟩,
    move (by omega) im.info.length,by omega⟩,by unfold MakerDynamic.data;omega,
    move (j:=dataPtr q.first) (by omega) im.data,by omega⟩,
    stage.1.id,by omega,?_⟩
  rw [SvmState.readU8,kept lay stage.2 _ (by omega) (by omega)]
  exact im.executable

theorem above (h : Input s p len xs rt (rows b rest)) :
    s.stackSp.toNat ≤ (accPtr p xs 11).toNat := by
  have m := DefaultPendingInput.many h
  have lo := (BankFundSpace.slot h.bank (i:=0) (by omega) (StartInput.first (a:=b.g) (b:=b.d) (d:=b.m) (sys:=b.st) (rest:=b.risk::b.ma::b.ip::b.l::b.r::b.dst::b.sys::rest) h)).low
  exact Nat.le_trans (Nat.le_trans h.bank.low lo) (BankFundSpace.monotone h.bank (by decide) m)

theorem ready (h : Input s p len xs rt (rows b rest)) (diff : distinct b)
    (stage : DefaultPendingAllocation.Staged s t (slots p xs len) rt b) :
    Ready t (slots p xs len).pid (slots p xs len).first rt rest := by
  have lay := DefaultPendingSpace.layout h diff
  have hi := above h
  refine ⟨Nat.le_trans stage.2.stack hi,?_⟩
  rintro r rfl marker
  have high := lay.page
  have mark := (kept lay stage.2 _ hi (by
    change (dataPtr (slots p xs len).dst).toNat+198 ≤ (slots p xs len).first.toNat;omega)).symm.trans marker
  have idx : 11 < xs.length := by rw [←h.count];exact Nat.lt_succ_self _
  have orig := BankDescriptor.original h.bank idx (BankObserved.initial s) mark
  have descr := BankFundSpace.slot h.bank idx orig
  have data := descr.data
  have bound := (dataPtr (accPtr p xs 11)).toNat_lt
  have exactRow : (rows b [r])[11]? = some r := rfl
  refine lifted ?_ lay (by change (accPtr p xs 11).toNat + 88 < 2^64;omega) stage
  rw [Option.some.inj (exactRow.symm.trans (h.original 11 idx orig))]
  exact (BankSlot.setup h.bank.wire h.bank.low (member idx) orig).1

theorem disjoint (h : Input s p len xs rt (rows b rest)) (diff : distinct b)
    (small : rest.length ≤ 1) :
    Exact s (slots p xs len).first rest ↔ ((rows b rest).map (·.raw.account.key)).Nodup := by
  cases rest with
  | nil => exact iff_of_true (.inl rfl) diff
  | cons r tail =>
    have eq : tail = [] := by simpa using small
    subst tail
    have idx : 11 < xs.length := by rw [←h.count];exact Nat.lt_succ_self _
    have marker : s.mem (accPtr p xs 11) = ABI.nonDupMarker ↔ (descriptor xs 11).isDup = false := by
      refine ⟨BankDescriptor.original h.bank idx (BankObserved.initial s),fun orig => ?_⟩
      have mark := BankWithdrawalCursor.read h.bank (BankObserved.initial s) idx
      rw [BankWithdrawalCursor.marker,ite_eq_right (by simp [orig])] at mark
      exact mark
    rw [Exact,or_iff_right (by simp),show (slots p xs len).first = accPtr p xs 11 by rfl,
      marker,MarketReservesInput.fresh h idx]
    change r.raw.account.key ∉ (rows b []).map (·.raw.account.key) ↔
      (((rows b []) ++ [r]).map (·.raw.account.key)).Nodup
    rw [List.map_append,List.nodup_append]
    unfold distinct at diff
    simp [diff]

end Program.DefaultPendingRemaining
