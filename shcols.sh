#!/bin/sh

ARR_LEADER="^"
DICT_LEADER="%"
ELE_SEP="|"
KEY_SEP=":"
ENC_VAL_PAT="[a-zA-Z0-9=]*"

encode()
{
    echo "$1" | base64
}

decode()
{
    echo "$1" | base64 -d
}

is_array()
{
    if [ "$(echo "$1" | cut -c 1)" = "${ARR_LEADER}" ]
    then
        return 0
    else
        return 1
    fi
}

is_dict()
{
    if [ "$(echo "$1" | cut -c 1)" = "${DICT_LEADER}" ]
    then
        return 0
    else
        return 1
    fi
}

check_is_array()
{
    if ! is_array "$1"
    then
        echo "$1 is not an encoded array"
        return 1
    fi
    return 0
}

check_is_dict()
{
    if ! is_dict "$1"
    then
        echo "$1 is not an encoded dict"
        return 1
    fi
    return 0
}

array_create()
{
    RET_AR="${ARR_LEADER}"
    for i in $@
    do
        RET_AR="${RET_AR}$(encode $i)${ELE_SEP}"
    done
    echo "${RET_AR}"
}

struct_len()
{
    if echo "$1" | grep -q "${ELE_SEP}"
    then
        echo "$1" | tr -cd "${ELE_SEP}" | wc -c | tr -d ' '
    else
        echo "0"
    fi
}

array_len()
{
    if ! check_is_array "$1"
    then
        return 1
    fi
    struct_len "$1"
}

dict_len()
{
    if ! check_is_dict "$1"
    then
        return 1
    fi
    struct_len "$1"
}

array_get_element()
{
    ARR="$1"
    shift
    INDEX="$1"
    shift
    if [ "${INDEX}" -ge "$(array_len "${ARR}")" ]
    then
        echo "invalid index ${INDEX}"
        return 1
    fi
    RET_ELE="$(decode $(echo "${ARR}" | cut -d "${ARR_LEADER}" -f 2- | cut -d "${ELE_SEP}" -f "$(expr ${INDEX} + 1)"))"
    if [ "$#" -gt 0 ]
    then
        if is_dict "${RET_ELE}"
        then
            dict_get_element "${RET_ELE}" "$@"
        elif is_array "${RET_ELE}"
        then
            array_get_element "${RET_ELE}" "$@"
        else
            echo "${RET_ELE} is not a structure"
            return 1
        fi
    else
        echo "${RET_ELE}"
    fi
}

array_insert_element()
{
    ARR="$1"
    shift
    INDEX="$1"
    shift
    AR_LEN="$(array_len "${ARR}")"
    if [ "${INDEX}" -gt "${AR_LEN}" ]
    then
        echo "invalid insert point ${INDEX}"
        return 1
    fi
    NEW_ELE_RAW="$1"
    if [ "$#" -gt 1 ]
    then
        NEW_ELE_RAW="$(struct_set_element $(struct_get_element "${ARR}" "${INDEX}") "$@")"
    fi
    NEW_ELE="$(encode "${NEW_ELE_RAW}")"
    if [ "${INDEX}" -eq 0 ]
    then
        echo "${ARR_LEADER}${NEW_ELE}${ELE_SEP}$(echo "${ARR}" | tr -d "${ARR_LEADER}")"
    elif [ "${INDEX}" -eq "${AR_LEN}" ]
    then
        echo "${ARR}${NEW_ELE}${ELE_SEP}"
    else
        BEFORE_AR=$(echo "${ARR}" | cut -d "${ELE_SEP}" -f 1-"${INDEX}")
        AFTER_AR=$(echo "${ARR}" | cut -d "${ELE_SEP}" -f "$(expr ${INDEX} + 1)"-)
        echo "${BEFORE_AR}${ELE_SEP}${NEW_ELE}${ELE_SEP}${AFTER_AR}"
    fi
}

array_append()
{
    array_insert_element "$1" "$(array_len "$1")" "$2"
}

array_set_element()
{
    ARR="$1"
    shift
    INDEX="$1"
    shift
    AR_LEN="$(array_len "${ARR}")"
    if [ "${INDEX}" -ge "${AR_LEN}" ]
    then
        echo "invalid element ${INDEX}"
        return 1
    fi
    NEW_ELE_RAW="$1"
    if [ "$#" -gt 1 ]
    then
        NEW_ELE_RAW="$(struct_set_element $(struct_get_element "${ARR}" "${INDEX}") "$@")"
    fi
    NEW_ELE="$(encode "${NEW_ELE_RAW}")"
    BEFORE_AR="${ARR_LEADER}"
    if [ "${INDEX}" -gt 0 ]
    then
        BEFORE_AR=$(echo "${ARR}" | cut -d "${ELE_SEP}" -f 1-"${INDEX}")
        NEW_ELE="${ELE_SEP}${NEW_ELE}"
    fi
    AFTER_AR=$(echo "${ARR}" | cut -d "${ELE_SEP}" -f "$(expr ${INDEX} + 2)"-)
    echo "${BEFORE_AR}${NEW_ELE}${ELE_SEP}${AFTER_AR}"
}

print_array()
{
    if ! check_is_array "$1"
    then
        return 1
    fi
    RET_STR="["
    ARR_LEN="$(array_len "$1")"
    for i in $(seq 0 $(expr "${ARR_LEN}" - 1))
    do
        ELE="$(array_get_element "$1" "$i")"
        if [ "$(echo "${ELE}" | cut -c1)" = "${ARR_LEADER}" ]
        then
            ELE="$(print_array "${ELE}")"
        fi
        RET_STR="${RET_STR}${ELE}"
        if [ "$i" -lt "$(expr ${ARR_LEN} - 1)" ]
        then
            RET_STR="${RET_STR}, "
        fi
    done
    RET_STR="${RET_STR}]"
    echo "${RET_STR}"
}

dict_set_element()
{
    if ! check_is_dict "$1"
    then
        return 1
    fi
    DICT="$1"
    shift
    KEY="$1"
    shift
    ENC_KEY="$(encode "${KEY}")"
    ENC_ITEM_RAW="$1"
    if [ "$#" -gt 1 ]
    then
        ENC_ITEM_RAW="$(struct_set_element $(struct_get_element "${DICT}" "${KEY}") "$@")"
    fi
    ENC_ITEM="$(encode "${ENC_ITEM_RAW}")"
    if ! echo "${DICT}" | grep -q "${ENC_KEY}${KEY_SEP}"
    then
        echo "${DICT}${ENC_KEY}${KEY_SEP}${ENC_ITEM}${ELE_SEP}"
    else
        echo "${DICT}" | sed "s/${ENC_KEY}${KEY_SEP}${ENC_VAL_PAT}/${ENC_KEY}${KEY_SEP}${ENC_ITEM}/"
    fi
}

dict_get_element()
{
    if ! check_is_dict "$1"
    then
        return 1
    fi
    DICT="$1"
    shift
    KEY="$1"
    shift
    ENC_KEY="$(encode "${KEY}")"
    if ! echo "${DICT}" | grep -q "${ENC_KEY}:"
    then
        echo "dict has no key ${KEY}"
        return 1
    else
        RET_ELE="$(decode $(echo "${DICT}" | grep -o "${ENC_KEY}${KEY_SEP}${ENC_VAL_PAT}" | cut -d "${KEY_SEP}" -f 2))"
        if [ "$#" -gt 0 ]
        then
            if is_dict "${RET_ELE}"
            then
                dict_get_element "${RET_ELE}" "$@"
            elif is_array "${RET_ELE}"
            then
                array_get_element "${RET_ELE}" "$@"
            else
                echo "${RET_ELE} is not a structure"
                return 1
            fi
        else
            echo "${RET_ELE}"
        fi
    fi
}

struct_get_element()
{
    if is_dict "$1"
    then
        dict_get_element "$@"
    elif is_array "$1"
    then
        array_get_element "$@"
    else
        echo "$1 is not a structure"
        return 1
    fi
}

struct_set_element()
{
    if is_dict "$1"
    then
        dict_set_element "$@"
    elif is_array "$1"
    then
        array_set_element "$@"
    else
        echo "$1 is not a structure"
        return 1
    fi
}

dict_create()
{
    if [ "$(expr "$#" % 2)" != 0 ]
    then
        echo "Number of arguments must be even (key1 value1 key2 value2 ... etc)"
        return 1
    fi
    CREATE_DICT="${DICT_LEADER}"
    while [ "$#" -gt 0 ]
    do
        CREATE_KEY="$1"
        shift
        CREATE_ITEM="$1"
        shift
        CREATE_DICT="$(dict_set_element "${CREATE_DICT}" "${CREATE_KEY}" "${CREATE_ITEM}")"
    done
    echo "${CREATE_DICT}"
}

print_dict()
{
    if ! check_is_dict "$1"
    then
        return 1
    fi
    RET_STR="{"
    DICT_LEN=$(dict_len "$1")
    CUR_ELE=0
    if [ "${DICT_LEN}" -gt 0 ]
    then
        for i in $(echo "$1" | tr -d "${DICT_LEADER}" | tr "${ELE_SEP}" ' ')
        do
            CUR_ELE="$(expr ${CUR_ELE} + 1)"
            PRINT_KEY=$(decode $(echo "$i" | cut -d "${KEY_SEP}" -f 1))
            PRINT_ITEM=$(decode_or_print $(echo "$i" | cut -d "${KEY_SEP}" -f 2))
            RET_STR="${RET_STR}${PRINT_KEY}: ${PRINT_ITEM}"
            if [ "${CUR_ELE}" -lt "${DICT_LEN}" ]
            then
                RET_STR="${RET_STR}, "
            fi
        done
    fi
    RET_STR="${RET_STR}}"
    echo "${RET_STR}"
}

decode_or_print()
{
    DECODED="$(decode "$1")"
    if is_dict "${DECODED}"
    then
        print_dict "${DECODED}"
    elif is_array "${DECODED}"
    then
        print_array "${DECODED}"
    else
        echo "${DECODED}"
    fi
}

ARR=$(array_create)
ARR=$(array_append ${ARR} "cheese")
ARR=$(array_append ${ARR} "fries")
ARR=$(array_append ${ARR} "chicken")
ARR=$(array_append ${ARR} "chips")
ARR=$(array_append ${ARR} ${ARR})

print_array ${ARR}

DICT=$(dict_create)
DICT=$(dict_set_element "${DICT}" "cheese" "fries")
DICT=$(dict_set_element "${DICT}" "chicken" "cheese")
DICT=$(dict_set_element "${DICT}" "fries" "blah")
DICT=$(dict_set_element "${DICT}" "cheese" "blah")

dict_get_element "${DICT}" "chicken"

DICT="$(dict_set_element "${DICT}" "fries" "${ARR}")"
DICT_2="$(struct_set_element "${DICT}" "fries" 4 $(array_append $(struct_get_element "${DICT}" "fries" 4) "test"))"
print_dict "${DICT}"
print_dict "${DICT_2}"

